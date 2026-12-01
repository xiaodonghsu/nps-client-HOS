/**
 * 入向字节流组装器：把 TCP 收到的任意分片的 ArrayBuffer 组装成字节流，
 * 支持按精确长度取出（不足时不消费、返回 null）。
 * 仅在单线程异步模型下使用，不需要锁。
 */
export class ByteStream {
  private chunks: Uint8Array[] = [];
  private totalLen: number = 0;

  get length(): number {
    return this.totalLen;
  }

  feed(data: ArrayBuffer): void {
    if (data.byteLength <= 0) {
      return;
    }
    this.chunks.push(new Uint8Array(data));
    this.totalLen += data.byteLength;
  }

  has(n: number): boolean {
    return this.totalLen >= n;
  }

  /** 精确取出 n 字节；不足时返回 null 且不消费任何数据 */
  readExact(n: number): ArrayBuffer | null {
    if (n <= 0) {
      return new ArrayBuffer(0);
    }
    if (this.totalLen < n) {
      return null;
    }
    const out = new Uint8Array(n);
    let copied = 0;
    while (copied < n) {
      const head = this.chunks[0];
      const need = n - copied;
      const avail = head.length;
      if (avail <= need) {
        out.set(head, copied);
        copied += avail;
        this.chunks.shift();
        this.totalLen -= avail;
      } else {
        out.set(head.subarray(0, need), copied);
        this.chunks[0] = head.subarray(need);
        copied += need;
        this.totalLen -= need;
      }
    }
    return out.buffer;
  }

  clear(): void {
    this.chunks = [];
    this.totalLen = 0;
  }
}
