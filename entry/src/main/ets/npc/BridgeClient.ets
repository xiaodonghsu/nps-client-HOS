import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { TcpConn } from './TcpConn';
import { Md5Util } from './Md5Util';

/** nps 协议版本（服务端强校验）与客户端版本 */
export class BridgeVersion {
  static readonly PROTO: string = '0.26.0';
  static readonly CLIENT: string = '0.26.10';
}

export class BridgeRole {
  static readonly MAIN: string = 'main';
  static readonly CHAN: string = 'chan';
}

/**
 * nps 桥接握手（全部小端）：
 * 1. 发 "TST"
 * 2. 发 [u32 len] 协议版本 "0.26.0"
 * 3. 发 [u32 len] 客户端版本 "0.26.10"
 * 4. 收 32 字节 md5hex(协议版本) 并校验
 * 5. 发 32 字节 md5hex(vkey)
 * 6. 收 4 字节 "sucs"/"vkey"
 * 7. 发 4 字节用途 "main"/"chan"
 */
export class BridgeClient {
  static async connect(host: string, port: number, vkey: string, role: string,
    timeoutMs: number): Promise<TcpConn> {
    const encoder: util.TextEncoder = new util.TextEncoder();
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    const conn: TcpConn = await TcpConn.connect(host, port, timeoutMs);
    try {
      // 1. test flag
      await BridgeClient.sendText(conn, encoder, 'TST');
      // 2/3. 版本号
      await conn.send(BridgeClient.lenPrefixed(encoder, BridgeVersion.PROTO));
      await conn.send(BridgeClient.lenPrefixed(encoder, BridgeVersion.CLIENT));
      // 4. 校验服务端 md5(协议版本)
      const md5Buf: ArrayBuffer | null = await conn.waitData(32, timeoutMs);
      if (md5Buf === null) {
        throw new Error('握手超时：等待服务端版本校验');
      }
      const expectMd5: string = await Md5Util.md5Hex(BridgeVersion.PROTO);
      const gotMd5: string = decoder.decodeToString(new Uint8Array(md5Buf));
      if (gotMd5 !== expectMd5) {
        throw new Error(`服务端协议版本不匹配（期望 md5(${BridgeVersion.PROTO})=${expectMd5}，实际 ${gotMd5}）`);
      }
      // 5. vkey 校验
      const vkeyMd5: string = await Md5Util.md5Hex(vkey);
      await BridgeClient.sendText(conn, encoder, vkeyMd5);
      // 6. 结果标志
      const flagBuf: ArrayBuffer | null = await conn.waitData(4, timeoutMs);
      if (flagBuf === null) {
        throw new Error('握手超时：等待 vkey 校验结果');
      }
      const flag: string = decoder.decodeToString(new Uint8Array(flagBuf));
      if (flag === 'vkey') {
        throw new Error('vkey 验证失败，请检查客户端密钥');
      }
      if (flag !== 'sucs') {
        throw new Error(`vkey 校验返回异常标志: ${flag}`);
      }
      // 7. 用途
      await BridgeClient.sendText(conn, encoder, role);
      return conn;
    } catch (e) {
      conn.close();
      const err = e as BusinessError;
      throw new Error(`桥接握手失败: ${err.message}`);
    }
  }

  /** 发送 utf-8 文本（复制到精确长度的 ArrayBuffer，避免 ArrayBufferLike 结构类型问题） */
  private static async sendText(conn: TcpConn, encoder: util.TextEncoder, text: string): Promise<void> {
    const u8: Uint8Array = encoder.encodeInto(text);
    const buf: ArrayBuffer = new ArrayBuffer(u8.byteLength);
    new Uint8Array(buf).set(u8);
    await conn.send(buf);
  }

  /** [u32 小端 len][utf-8 content] */
  static lenPrefixed(encoder: util.TextEncoder, text: string): ArrayBuffer {
    const content: Uint8Array = encoder.encodeInto(text);
    const buf: ArrayBuffer = new ArrayBuffer(4 + content.length);
    const view: DataView = new DataView(buf);
    view.setInt32(0, content.length, true);
    new Uint8Array(buf).set(content, 4);
    return buf;
  }
}
