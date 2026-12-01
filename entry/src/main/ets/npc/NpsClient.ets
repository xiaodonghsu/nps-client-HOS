import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { TcpConn } from './TcpConn';
import { BridgeClient, BridgeRole } from './BridgeClient';
import { NpsMuxSession } from './NpsMuxSession';
import { MuxStream } from './MuxStream';
import { LinkInfo } from './LinkInfo';
import { NpcConfig } from './NpcConfig';
import { ByteStream } from './ByteStream';

export type NpcLogLevel = 'info' | 'warn' | 'error';

export interface NpcStats {
  rxBytes: number;
  txBytes: number;
  activeStreams: number;
  totalStreams: number;
  reconnectCount: number;
  /** 已连接时间戳（ms），0 = 未连接 */
  connectedSince: number;
}

const LINK_READ_TIMEOUT_MS: number = 15000;
const RELAY_READ_CHUNK: number = 16384;

/**
 * nps 客户端编排器：
 * - main 信令连接 + chan 隧道连接（各自完成桥接握手）
 * - chan 上跑 nps-mux 会话，收到新流后按 Link 信息拨号并双向转发
 * - 断线后 5s 自动重连（stop() 后不再重连）
 */
export class NpsClient {
  private cfg: NpcConfig;
  private logFn: (level: NpcLogLevel, msg: string) => void;
  private running: boolean = false;
  private mainConn: TcpConn | null = null;
  private chanConn: TcpConn | null = null;
  private mux: NpsMuxSession | null = null;
  private textDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  private rxBytes: number = 0;
  private txBytes: number = 0;
  private activeStreams: number = 0;
  private totalStreams: number = 0;
  private reconnectCount: number = 0;
  private connectedSince: number = 0;

  constructor(cfg: NpcConfig, logFn: (level: NpcLogLevel, msg: string) => void) {
    this.cfg = cfg;
    this.logFn = logFn;
  }

  start(): void {
    if (this.running) {
      return;
    }
    this.running = true;
    this.rxBytes = 0;
    this.txBytes = 0;
    this.activeStreams = 0;
    this.totalStreams = 0;
    this.reconnectCount = 0;
    this.runLoop();
  }

  stop(): void {
    this.running = false;
    this.teardown();
    this.logFn('info', '客户端已停止');
  }

  isRunning(): boolean {
    return this.running;
  }

  isConnected(): boolean {
    return this.connectedSince > 0 && this.mux !== null && !this.mux.isClosed();
  }

  getStats(): NpcStats {
    const stats: NpcStats = {
      rxBytes: this.rxBytes,
      txBytes: this.txBytes,
      activeStreams: this.activeStreams,
      totalStreams: this.totalStreams,
      reconnectCount: this.reconnectCount,
      connectedSince: this.connectedSince
    };
    return stats;
  }

  private async runLoop(): Promise<void> {
    while (this.running) {
      try {
        await this.connectOnce();
      } catch (e) {
        const msg: string = e instanceof Error ? e.message : `${e}`;
        this.logFn('error', `连接失败: ${msg}`);
      }
      if (this.running) {
        this.reconnectCount++;
        this.logFn('info', '5 秒后重连...');
        await this.sleep(5000);
      }
    }
  }

  /** 建立连接直到会话结束（或失败抛出） */
  private async connectOnce(): Promise<void> {
    this.logFn('info', `正在连接 ${this.cfg.serverAddr}:${this.cfg.bridgePort} ...`);
    // main 信令连接
    const mainConn: TcpConn = await BridgeClient.connect(this.cfg.serverAddr, this.cfg.bridgePort,
      this.cfg.vkey, BridgeRole.MAIN, 10000);
    this.mainConn = mainConn;
    this.logFn('info', 'main 信令连接已建立');
    // main 读循环（flags：udpc=忽略 / clse=被服务端关闭）
    this.startMainLoop(mainConn);
    // chan 隧道连接
    let chanConn: TcpConn;
    try {
      chanConn = await BridgeClient.connect(this.cfg.serverAddr, this.cfg.bridgePort,
        this.cfg.vkey, BridgeRole.CHAN, 10000);
    } catch (e) {
      mainConn.close();
      this.mainConn = null;
      const err = e as BusinessError;
      throw new Error(err.message);
    }
    this.chanConn = chanConn;
    this.logFn('info', 'chan 隧道连接已建立');
    // mux 会话，等待其结束
    await new Promise<void>((resolve: () => void) => {
      this.mux = NpsMuxSession.create(chanConn, {
        onStream: (stream: MuxStream): void => {
          this.handleStream(stream);
        },
        onClose: (reason: string): void => {
          this.logFn('warn', `mux 会话关闭: ${reason}`);
          this.connectedSince = 0;
          this.teardown();
          resolve();
        }
      });
      this.connectedSince = Date.now();
      this.logFn('info', '已连接服务器，等待隧道流量...');
    });
  }

  /** main 连接读循环：读取 4 字节 flags 并处理 */
  private startMainLoop(conn: TcpConn): void {
    const loop: () => Promise<void> = async (): Promise<void> => {
      while (!conn.isClosed()) {
        const head: ArrayBuffer | null = await conn.waitData(4, 0);
        if (head === null) {
          if (this.running && conn === this.mainConn) {
            this.logFn('warn', 'main 信令连接断开');
            this.teardown();
          }
          return;
        }
        const flag: string = this.textDecoder.decodeToString(new Uint8Array(head));
        if (flag === 'udpc') {
          // p2p 通知：两个 [len][content] 字段，MVP 忽略
          const first: ArrayBuffer | null = await this.readMainLenPrefixed(conn);
          const second: ArrayBuffer | null = await this.readMainLenPrefixed(conn);
          if (first === null || second === null) {
            return;
          }
          this.logFn('info', '收到 p2p(udpc) 通知，当前版本不支持 p2p，已忽略');
        } else if (flag === 'clse') {
          this.logFn('warn', '服务端要求断开(clse)，可能被其他客户端顶替');
          this.teardown();
          return;
        } else {
          this.logFn('info', `main 收到未知标志: ${flag}`);
        }
      }
    };
    loop();
  }

  /** main 连接上的 [u32 len][content] 读取（udpc 字段），失败返回 null */
  private async readMainLenPrefixed(conn: TcpConn): Promise<ArrayBuffer | null> {
    const lenBuf: ArrayBuffer | null = await conn.waitData(4, 0);
    if (lenBuf === null) {
      return null;
    }
    const len: number = new DataView(lenBuf).getInt32(0, true);
    if (len <= 0 || len > 65536) {
      return new ArrayBuffer(0);
    }
    return conn.waitData(len, 0);
  }

  /** 收到新流：读取 Link JSON，按类型分发 */
  private async handleStream(stream: MuxStream): Promise<void> {
    this.totalStreams++;
    const link: LinkInfo | null = await this.readLinkInfo(stream);
    if (link === null) {
      this.logFn('error', `流 ${stream.streamId}: 解析 Link 信息失败，关闭流`);
      stream.close();
      return;
    }
    if (link.crypt || link.compress) {
      this.logFn('error', `流 ${stream.streamId}: 服务端任务启用了 crypt/compress，当前版本不支持，请在 Web 端关闭`);
      stream.close();
      return;
    }
    if (link.connType === 'tcp' || link.connType === 'http') {
      await this.relayStream(stream, link);
      return;
    }
    this.logFn('warn', `流 ${stream.streamId}: 不支持的连接类型 ${link.connType}`);
    stream.close();
  }

  /** 读取流上的 Link JSON：[u32 len][utf-8 json]，整体限时 15s */
  private async readLinkInfo(stream: MuxStream): Promise<LinkInfo | null> {
    const linkPromise: Promise<LinkInfo | null> = this.doReadLinkInfo(stream);
    const timeoutPromise: Promise<LinkInfo | null> = new Promise<LinkInfo | null>(
      (resolve: (value: LinkInfo | null) => void) => {
        setTimeout(() => {
          resolve(null);
        }, LINK_READ_TIMEOUT_MS);
      });
    return Promise.race<LinkInfo | null>([linkPromise, timeoutPromise]);
  }

  private async doReadLinkInfo(stream: MuxStream): Promise<LinkInfo | null> {
    const acc: ByteStream = new ByteStream();
    // 4 字节长度头
    while (acc.length < 4) {
      const seg: Uint8Array | null = await stream.read();
      if (seg === null) {
        return null;
      }
      acc.feed(NpsClient.exactBuffer(seg));
    }
    const headBuf: ArrayBuffer | null = acc.readExact(4);
    if (headBuf === null) {
      return null;
    }
    const len: number = new DataView(headBuf).getInt32(0, true);
    if (len <= 0 || len > 65536) {
      return null;
    }
    while (acc.length < len) {
      const seg: Uint8Array | null = await stream.read();
      if (seg === null) {
        return null;
      }
      acc.feed(NpsClient.exactBuffer(seg));
    }
    const jsonBuf: ArrayBuffer | null = acc.readExact(len);
    if (jsonBuf === null) {
      return null;
    }
    const jsonText: string = this.textDecoder.decodeToString(new Uint8Array(jsonBuf));
    return LinkInfo.parse(jsonText);
  }

  /** tcp/http 转发：拨号 link.host 并双向泵 */
  private async relayStream(stream: MuxStream, link: LinkInfo): Promise<void> {
    const parts: string[] = link.host.split(':');
    if (parts.length !== 2) {
      this.logFn('error', `流 ${stream.streamId}: 非法目标地址 ${link.host}`);
      stream.close();
      return;
    }
    const host: string = parts[0];
    const port: number = Number.parseInt(parts[1], 10);
    if (host.length === 0 || Number.isNaN(port) || port < 1 || port > 65535) {
      this.logFn('error', `流 ${stream.streamId}: 非法目标地址 ${link.host}`);
      stream.close();
      return;
    }
    let target: TcpConn;
    try {
      target = await TcpConn.connect(host, port, link.dialTimeoutMs);
    } catch (e) {
      this.logFn('warn', `流 ${stream.streamId}: 连接目标 ${link.host} 失败`);
      stream.close();
      return;
    }
    this.logFn('info', `流 ${stream.streamId}: ${link.connType} ${link.remoteAddr} → ${link.host}`);
    this.activeStreams++;
    let finished: boolean = false;
    const finish: () => void = (): void => {
      if (finished) {
        return;
      }
      finished = true;
      this.activeStreams--;
      stream.close();
      target.close();
    };
    target.onClose(() => {
      finish();
    });
    // 隧道流 → 本地目标
    const pumpUp: Promise<void> = (async (): Promise<void> => {
      try {
        while (true) {
          const seg: Uint8Array | null = await stream.read();
          if (seg === null) {
            break;
          }
          this.rxBytes += seg.length;
          await target.send(NpsClient.exactBuffer(seg));
        }
      } catch (e) {
        // 目标连接已断开，由 finish 统一清理
      }
      finish();
    })();
    // 本地目标 → 隧道流
    const pumpDown: Promise<void> = (async (): Promise<void> => {
      try {
        while (true) {
          const buf: ArrayBuffer | null = await target.waitAvailable(RELAY_READ_CHUNK, 0);
          if (buf === null) {
            break;
          }
          this.txBytes += buf.byteLength;
          await stream.write(new Uint8Array(buf));
        }
      } catch (e) {
        // 流已关闭，由 finish 统一清理
      }
      finish();
    })();
    await Promise.all([pumpUp, pumpDown]);
  }

  private teardown(): void {
    if (this.mux !== null) {
      const m: NpsMuxSession = this.mux;
      this.mux = null;
      m.close('client teardown');
    }
    if (this.mainConn !== null) {
      this.mainConn.close();
      this.mainConn = null;
    }
    if (this.chanConn !== null) {
      this.chanConn.close();
      this.chanConn = null;
    }
    this.connectedSince = 0;
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, ms);
    });
  }

  /** 取 Uint8Array 的精确副本（避免 ArrayBufferLike 结构类型与 view 偏移问题） */
  private static exactBuffer(seg: Uint8Array): ArrayBuffer {
    const out: ArrayBuffer = new ArrayBuffer(seg.byteLength);
    new Uint8Array(out).set(seg);
    return out;
  }
}
