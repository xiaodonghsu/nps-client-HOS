import { socket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ByteStream } from './ByteStream';

interface WaitEntry {
  needed: number;
  resolve: (data: ArrayBuffer | null) => void;
  timerId: number;
}

/**
 * 对 @ohos.net.socket TCPSocket 的封装：
 * - 串行化写入（promise 链互斥，保证发送顺序）
 * - 内置 ByteStream 组包 + waitData 按需读取
 * - close/error 事件统一回调
 */
export class TcpConn {
  private sock: socket.TCPSocket;
  private recvBuf: ByteStream = new ByteStream();
  private waiters: WaitEntry[] = [];
  private sendChain: Promise<void> = Promise.resolve();
  private closed: boolean = false;
  private closeCb: (() => void) | null = null;
  private closeCbFired: boolean = false;

  private constructor(sock: socket.TCPSocket) {
    this.sock = sock;
    this.sock.on('message', (info: socket.SocketMessageInfo) => {
      this.recvBuf.feed(info.message);
      this.dispatchWaiters();
    });
    this.sock.on('close', () => {
      this.markClosed();
    });
    this.sock.on('error', (err: BusinessError) => {
      this.markClosed();
    });
  }

  static async connect(host: string, port: number, timeoutMs: number): Promise<TcpConn> {
    const sock: socket.TCPSocket = socket.constructTCPSocketInstance();
    const conn: TcpConn = new TcpConn(sock);
    const address: socket.NetAddress = { address: host, port: port };
    try {
      await sock.connect({ address: address, timeout: timeoutMs });
    } catch (e) {
      conn.closed = true;
      try {
        sock.close();
      } catch (ignore) {
        // already closed
      }
      const err = e as BusinessError;
      throw new Error(`connect ${host}:${port} failed: ${err.code} ${err.message}`);
    }
    return conn;
  }

  isClosed(): boolean {
    return this.closed;
  }

  onClose(cb: () => void): void {
    this.closeCb = cb;
    if (this.closed) {
      this.fireCloseCb();
    }
  }

  /** 等待累计 n 字节可读；连接先关闭则 resolve(null)；timeoutMs>0 时超时 resolve(null) */
  waitData(n: number, timeoutMs: number): Promise<ArrayBuffer | null> {
    return new Promise<ArrayBuffer | null>((resolve) => {
      const entry: WaitEntry = {
        needed: n,
        resolve: resolve,
        timerId: -1
      };
      if (timeoutMs > 0) {
        entry.timerId = setTimeout(() => {
          this.removeWaiter(entry);
          resolve(null);
        }, timeoutMs);
      }
      if (this.closed) {
        if (entry.timerId >= 0) {
          clearTimeout(entry.timerId);
        }
        resolve(null);
        return;
      }
      this.waiters.push(entry);
      this.dispatchWaiters();
    });
  }

  /** 串行发送，保证调用顺序与写入顺序一致；连接已关闭时 reject */
  send(data: ArrayBuffer): Promise<void> {
    if (this.closed) {
      return Promise.reject(new Error('tcp conn closed'));
    }
    const task: Promise<void> = this.sendChain.then(async (): Promise<void> => {
      if (this.closed) {
        throw new Error('tcp conn closed');
      }
      await this.sock.send(data);
    });
    this.sendChain = task.catch(() => {
      // 链条继续，错误由调用方处理
    });
    return task;
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    try {
      this.sock.close();
    } catch (e) {
      // ignore
    }
    this.finishClose();
  }

  private markClosed(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.finishClose();
  }

  private finishClose(): void {
    const pending: WaitEntry[] = this.waiters;
    this.waiters = [];
    for (const entry of pending) {
      if (entry.timerId >= 0) {
        clearTimeout(entry.timerId);
      }
      entry.resolve(null);
    }
    this.fireCloseCb();
  }

  private fireCloseCb(): void {
    if (!this.closeCbFired && this.closeCb !== null) {
      this.closeCbFired = true;
      this.closeCb();
    }
  }

  private removeWaiter(entry: WaitEntry): void {
    const idx: number = this.waiters.indexOf(entry);
    if (idx >= 0) {
      this.waiters.splice(idx, 1);
    }
  }

  private dispatchWaiters(): void {
    while (this.waiters.length > 0) {
      const head: WaitEntry = this.waiters[0];
      if (!this.recvBuf.has(head.needed)) {
        return;
      }
      this.waiters.shift();
      if (head.timerId >= 0) {
        clearTimeout(head.timerId);
      }
      const data: ArrayBuffer | null = this.recvBuf.readExact(head.needed);
      head.resolve(data);
    }
  }
}
