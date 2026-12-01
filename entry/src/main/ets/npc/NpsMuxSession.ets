import { util } from '@kit.ArkTS';
import { TcpConn } from './TcpConn';
import { MuxFlag, MuxProtocol, PING_STREAM_ID, MuxWindowInfo } from './MuxProtocol';
import { MuxStream } from './MuxStream';

export interface MuxSessionCallbacks {
  /** 服务端新建流（NEW_CONN）确认后回调 */
  onStream: (stream: MuxStream) => void;
  /** 会话关闭（连接断开 / ping 超时 / 主动关闭） */
  onClose: (reason: string) => void;
}

/**
 * nps-mux 会话（客户端角色）：
 * - 帧读循环解析 9 种 flag
 * - ping/pong 保活（每 5s，60 次未回包判定死亡）
 * - 收到 NEW_CONN 建流并回 NEW_CONN_OK
 */
export class NpsMuxSession {
  private conn: TcpConn;
  private callbacks: MuxSessionCallbacks;
  private streams: Map<number, MuxStream> = new Map<number, MuxStream>();
  private closed: boolean = false;
  private closeReasonSent: boolean = false;
  private pingTimerId: number = -1;
  private missedPings: number = 0;
  private textEncoder: util.TextEncoder = new util.TextEncoder();

  private constructor(conn: TcpConn, callbacks: MuxSessionCallbacks) {
    this.conn = conn;
    this.callbacks = callbacks;
    this.conn.onClose(() => {
      this.closeSession('tcp connection closed');
    });
  }

  static create(conn: TcpConn, callbacks: MuxSessionCallbacks): NpsMuxSession {
    const session: NpsMuxSession = new NpsMuxSession(conn, callbacks);
    session.startReadLoop();
    session.startPing();
    return session;
  }

  isClosed(): boolean {
    return this.closed;
  }

  close(reason: string): void {
    this.closeSession(reason);
  }

  getStreamCount(): number {
    return this.streams.size;
  }

  private startReadLoop(): void {
    this.readLoop();
  }

  private async readLoop(): Promise<void> {
    while (!this.closed) {
      const head: ArrayBuffer | null = await this.conn.waitData(5, 0);
      if (head === null) {
        this.closeSession('read failed: connection closed');
        return;
      }
      const view: DataView = new DataView(head);
      const flag: number = view.getUint8(0);
      const id: number = view.getInt32(1, true);
      switch (flag) {
        case MuxFlag.PING: {
          const content: Uint8Array | null = await this.readLenPrefixed();
          if (content === null) {
            this.closeSession('read ping failed');
            return;
          }
          await this.send(MuxProtocol.encodeDataPack(MuxFlag.PING_RETURN, PING_STREAM_ID, content));
          break;
        }
        case MuxFlag.PING_RETURN: {
          const content: Uint8Array | null = await this.readLenPrefixed();
          if (content === null) {
            this.closeSession('read pong failed');
            return;
          }
          this.missedPings = 0;
          break;
        }
        case MuxFlag.NEW_MSG:
        case MuxFlag.NEW_MSG_PART: {
          const content: Uint8Array | null = await this.readLenPrefixed();
          if (content === null) {
            this.closeSession('read data failed');
            return;
          }
          const stream: MuxStream | undefined = this.streams.get(id);
          if (stream !== undefined) {
            stream.onIncomingData(content);
          }
          break;
        }
        case MuxFlag.MSG_SEND_OK: {
          const payload: ArrayBuffer | null = await this.conn.waitData(8, 0);
          if (payload === null) {
            this.closeSession('read window failed');
            return;
          }
          const info: MuxWindowInfo = MuxProtocol.parseWindowPayload(payload);
          const stream: MuxStream | undefined = this.streams.get(id);
          if (stream !== undefined) {
            stream.onWindowUpdate(info);
          }
          break;
        }
        case MuxFlag.NEW_CONN: {
          // 重复 id 防护：先关闭并移除旧流，避免覆盖泄漏
          const old: MuxStream | undefined = this.streams.get(id);
          if (old !== undefined) {
            this.streams.delete(id);
            old.close();
          }
          const stream: MuxStream = new MuxStream(id,
            (sid: number, read: number, maxSize: number): void => {
              this.handleSendAck(sid, read, maxSize);
            },
            (sid: number, isPart: boolean, data: Uint8Array): void => {
              this.handleSendData(sid, isPart, data);
            },
            (sid: number): void => {
              this.handleStreamClose(sid);
            });
          this.streams.set(id, stream);
          await this.send(MuxProtocol.encodeSignalPack(MuxFlag.NEW_CONN_OK, id));
          this.callbacks.onStream(stream);
          break;
        }
        case MuxFlag.CONN_CLOSE: {
          const stream: MuxStream | undefined = this.streams.get(id);
          if (stream !== undefined) {
            this.streams.delete(id);
            stream.onRemoteClose();
          }
          break;
        }
        case MuxFlag.NEW_CONN_OK:
        case MuxFlag.NEW_CONN_FAIL:
        default:
          // MVP：客户端不主动 NewConn，忽略
          break;
      }
    }
  }

  /** 读取 [u16 len][content]；连接关闭返回 null。len=0 返回空段（不是 null）。 */
  private async readLenPrefixed(): Promise<Uint8Array | null> {
    const lenBuf: ArrayBuffer | null = await this.conn.waitData(2, 0);
    if (lenBuf === null) {
      return null;
    }
    const lenView: DataView = new DataView(lenBuf);
    const len: number = lenView.getUint16(0, true);
    if (len === 0) {
      return new Uint8Array(0);
    }
    const content: ArrayBuffer | null = await this.conn.waitData(len, 0);
    if (content === null) {
      return null;
    }
    return new Uint8Array(content);
  }

  private startPing(): void {
    // 与 Go 一致：启动时立即发一次 ping，之后每 5s 一次
    this.sendPingNow();
    this.pingTimerId = setInterval(() => {
      if (this.closed) {
        return;
      }
      this.missedPings += 1;
      if (this.missedPings > 60) {
        this.closeSession('ping timeout (60 missed)');
        return;
      }
      this.sendPingNow();
    }, 5000);
  }

  private sendPingNow(): void {
    const now: string = new Date().toISOString();
    const content: Uint8Array = this.textEncoder.encodeInto(now);
    this.send(MuxProtocol.encodeDataPack(MuxFlag.PING, PING_STREAM_ID, content));
  }

  private handleSendAck(id: number, read: number, maxSize: number): void {
    if (this.closed) {
      return;
    }
    this.send(MuxProtocol.encodeWindowPack(id, read, maxSize));
  }

  private handleSendData(id: number, isPart: boolean, data: Uint8Array): void {
    if (this.closed) {
      return;
    }
    const flag: number = isPart ? MuxFlag.NEW_MSG_PART : MuxFlag.NEW_MSG;
    this.send(MuxProtocol.encodeDataPack(flag, id, data));
  }

  private handleStreamClose(id: number): void {
    const stream: MuxStream | undefined = this.streams.get(id);
    if (stream === undefined) {
      return;
    }
    this.streams.delete(id);
    if (!this.closed) {
      this.send(MuxProtocol.encodeSignalPack(MuxFlag.CONN_CLOSE, id));
    }
  }

  private async send(buf: ArrayBuffer): Promise<void> {
    if (this.closed) {
      return;
    }
    try {
      await this.conn.send(buf);
    } catch (e) {
      this.closeSession('send failed');
    }
  }

  private closeSession(reason: string): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    if (this.pingTimerId >= 0) {
      clearInterval(this.pingTimerId);
      this.pingTimerId = -1;
    }
    const streams: MuxStream[] = [];
    this.streams.forEach((stream: MuxStream) => {
      streams.push(stream);
    });
    this.streams.clear();
    for (const stream of streams) {
      stream.close();
    }
    this.conn.close();
    if (!this.closeReasonSent) {
      this.closeReasonSent = true;
      this.callbacks.onClose(reason);
    }
  }
}
