/**
 * nps-mux 帧格式（全部小端）：
 * [u8 flag][i32 id] + 按 flag 附加：
 *  - 数据类 flag(0/3/4/8)：[u16 len][content]，content ≤ MAX_SEGMENT_SIZE
 *  - 窗口类 flag(5)：[u32 read][u32 hi]，hi 的 bit31=wait、bit0~30=maxSize
 *  - 信令类 flag(1/2/6/7)：无附加
 */
export class MuxFlag {
  static readonly PING: number = 0;
  static readonly NEW_CONN_OK: number = 1;
  static readonly NEW_CONN_FAIL: number = 2;
  static readonly NEW_MSG: number = 3;
  static readonly NEW_MSG_PART: number = 4;
  static readonly MSG_SEND_OK: number = 5;
  static readonly NEW_CONN: number = 6;
  static readonly CONN_CLOSE: number = 7;
  static readonly PING_RETURN: number = 8;
}

/** 单个数据段最大长度（poolSizeWindow = 4096-2-4-4-1） */
export const MAX_SEGMENT_SIZE: number = 4085;
/** 初始窗口大小（maximumSegmentSize * 30） */
export const INITIAL_WINDOW: number = MAX_SEGMENT_SIZE * 30;
/** ping 使用的流 id */
export const PING_STREAM_ID: number = -1;

export interface MuxWindowInfo {
  maxSize: number;
  read: number;
  wait: boolean;
}

export class MuxProtocol {
  /** 编码数据类帧：[flag][id][u16 len][content] */
  static encodeDataPack(flag: number, id: number, content: Uint8Array): ArrayBuffer {
    const buf: ArrayBuffer = new ArrayBuffer(7 + content.length);
    const view: DataView = new DataView(buf);
    const bytes: Uint8Array = new Uint8Array(buf);
    view.setUint8(0, flag);
    view.setInt32(1, id, true);
    view.setUint16(5, content.length, true);
    bytes.set(content, 7);
    return buf;
  }

  /** 编码窗口确认帧：[5][id][u32 read][u32 maxSize(31bit, wait=0)] */
  static encodeWindowPack(id: number, read: number, maxSize: number): ArrayBuffer {
    const buf: ArrayBuffer = new ArrayBuffer(13);
    const view: DataView = new DataView(buf);
    view.setUint8(0, MuxFlag.MSG_SEND_OK);
    view.setInt32(1, id, true);
    view.setUint32(5, read, true);
    view.setUint32(9, maxSize & 0x7fffffff, true);
    return buf;
  }

  /** 编码信令帧（5 字节）：[flag][id] */
  static encodeSignalPack(flag: number, id: number): ArrayBuffer {
    const buf: ArrayBuffer = new ArrayBuffer(5);
    const view: DataView = new DataView(buf);
    view.setUint8(0, flag);
    view.setInt32(1, id, true);
    return buf;
  }

  /** 解析窗口帧载荷（8 字节）：低 u32 = read，高 u32：bit31=wait、bit0~30=maxSize */
  static parseWindowPayload(payload: ArrayBuffer): MuxWindowInfo {
    const view: DataView = new DataView(payload);
    const read: number = view.getUint32(0, true);
    const hi: number = view.getUint32(4, true);
    const info: MuxWindowInfo = {
      maxSize: hi & 0x7fffffff,
      read: read,
      wait: ((hi >>> 31) & 0x1) === 0x1
    };
    return info;
  }
}
