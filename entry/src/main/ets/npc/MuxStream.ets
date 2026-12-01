import { MAX_SEGMENT_SIZE, INITIAL_WINDOW, MuxWindowInfo } from './MuxProtocol';

/** 单条 mux 流：接收队列 + 未确认消费记账 + 发送窗口（严格对照 nps-mux conn.go 实现） */
export class MuxStream {
  readonly streamId: number;

  /** 会话回调：发送窗口确认帧 */
  private ackFn: (id: number, read: number, maxSize: number) => void;
  /** 会话回调：发送数据帧 */
  private dataFn: (id: number, isPart: boolean, data: Uint8Array) => void;
  /** 会话回调：发送关流帧 */
  private closeFn: (id: number) => void;

  // ---- 接收侧 ----
  private rxQueue: Uint8Array[] = [];
  private rxQueueLen: number = 0;
  private unackedRead: number = 0;
  private waiting: boolean = false;
  private rxEnded: boolean = false;
  private rxWaiter: ((data: Uint8Array | null) => void) | null = null;
  private readonly maxSize: number = INITIAL_WINDOW;

  // ---- 发送侧 ----
  private sendWindow: number = INITIAL_WINDOW;
  private sentCounter: number = 0;
  private sendWaiterResolve: (() => void) | null = null;
  private writeChain: Promise<void> = Promise.resolve();

  private closed: boolean = false;
  private closeSent: boolean = false;

  constructor(streamId: number,
    ackFn: (id: number, read: number, maxSize: number) => void,
    dataFn: (id: number, isPart: boolean, data: Uint8Array) => void,
    closeFn: (id: number) => void) {
    this.streamId = streamId;
    this.ackFn = ackFn;
    this.dataFn = dataFn;
    this.closeFn = closeFn;
  }

  isClosed(): boolean {
    return this.closed;
  }

  /** 会话收到数据帧时调用（flag=NEW_MSG / NEW_MSG_PART） */
  onIncomingData(content: Uint8Array): void {
    if (this.closed || this.rxEnded) {
      return; // 流已关闭，丢弃迟到数据
    }
    this.rxQueue.push(content);
    this.rxQueueLen += content.length;
    const remain: number = this.maxSize - this.rxQueueLen;
    if (remain === 0) {
      // 窗口耗尽：置 waiting，不确认，等待消费后再补确认（对照 Go: remain==0 时 wait=true）
      this.waiting = true;
    } else {
      this.ackFn(this.streamId, this.unackedRead, this.maxSize);
      this.unackedRead = 0;
    }
    this.wakeRx();
  }

  /** 会话收到窗口确认帧时调用（flag=MSG_SEND_OK） */
  onWindowUpdate(info: MuxWindowInfo): void {
    if (info.read > this.sentCounter) {
      return; // 非法确认，忽略（对照 Go: read > send 直接返回）
    }
    this.sentCounter -= info.read;
    if (info.maxSize > 0) {
      this.sendWindow = info.maxSize;
    }
    const w: (() => void) | null = this.sendWaiterResolve;
    this.sendWaiterResolve = null;
    if (w !== null) {
      w();
    }
  }

  /** 会话收到对端关流时调用（flag=CONN_CLOSE）：双向终止（对照 Go closingFlag） */
  onRemoteClose(): void {
    this.close();
  }

  /**
   * 读取一段数据；流结束返回 null（先排空已缓冲数据）。
   * 返回的 Uint8Array 为完整或不完整数据段（≤ MAX_SEGMENT_SIZE），调用方按字节流处理。
   */
  read(): Promise<Uint8Array | null> {
    if (this.rxQueue.length > 0) {
      return Promise.resolve(this.dequeue());
    }
    if (this.rxEnded || this.closed) {
      return Promise.resolve(null);
    }
    return new Promise<Uint8Array | null>((resolve) => {
      this.rxWaiter = resolve;
    });
  }

  /** 写入数据（内部按窗口与 4085 分段、串行化，保证顺序）。流已关闭时 reject。 */
  write(data: Uint8Array): Promise<void> {
    const task: Promise<void> = this.writeChain.then(async (): Promise<void> => {
      if (this.closed) {
        throw new Error('mux stream closed');
      }
      let offset: number = 0;
      while (offset < data.length) {
        if (this.closed) {
          throw new Error('mux stream closed');
        }
        const remain: number = this.sendWindow - this.sentCounter;
        if (remain <= 0) {
          await this.waitSendWindow();
          continue;
        }
        const segSize: number = Math.min(remain, MAX_SEGMENT_SIZE, data.length - offset);
        const isPart: boolean = (offset + segSize) < data.length;
        this.dataFn(this.streamId, isPart, data.subarray(offset, offset + segSize));
        this.sentCounter += segSize;
        offset += segSize;
      }
    });
    this.writeChain = task.catch(() => {
      // 保持链条存活，错误由调用方处理
    });
    return task;
  }

  /** 关闭流（幂等）：发送 CONN_CLOSE、唤醒等待者 */
  close(): void {
    this.rxEnded = true;
    this.rxQueue = [];
    this.rxQueueLen = 0;
    const rxw: ((data: Uint8Array | null) => void) | null = this.rxWaiter;
    this.rxWaiter = null;
    if (rxw !== null) {
      rxw(null);
    }
    const sdw: (() => void) | null = this.sendWaiterResolve;
    this.sendWaiterResolve = null;
    if (sdw !== null) {
      sdw();
    }
    if (!this.closeSent) {
      this.closeSent = true;
      this.closeFn(this.streamId);
    }
    this.closed = true;
  }

  private dequeue(): Uint8Array | null {
    const seg: Uint8Array | undefined = this.rxQueue.shift();
    if (seg === undefined) {
      return null;
    }
    this.rxQueueLen -= seg.length;
    // 消费记账 + 补确认（对照 Go receiveWindow.sendStatus 条件）
    this.unackedRead += seg.length;
    const remain: number = this.maxSize - this.rxQueueLen;
    if ((this.waiting && remain > 0) || this.unackedRead >= this.maxSize / 2 || remain === this.maxSize) {
      this.ackFn(this.streamId, this.unackedRead, this.maxSize);
      this.unackedRead = 0;
      this.waiting = false;
    }
    return seg;
  }

  private wakeRx(): void {
    if (this.rxWaiter !== null && this.rxQueue.length > 0) {
      const w: ((data: Uint8Array | null) => void) | null = this.rxWaiter;
      this.rxWaiter = null;
      if (w !== null) {
        const seg: Uint8Array | null = this.dequeue();
        w(seg);
      }
    }
  }

  private waitSendWindow(): Promise<void> {
    return new Promise<void>((resolve) => {
      const timerId: number = setTimeout(() => {
        if (this.sendWaiterResolve === resolveWrapper) {
          this.sendWaiterResolve = null;
        }
        resolve();
      }, 60000);
      const resolveWrapper: () => void = () => {
        clearTimeout(timerId);
        resolve();
      };
      this.sendWaiterResolve = resolveWrapper;
    });
  }
}
