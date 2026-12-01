import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

/** MD5 工具：标准 MD5，输出 32 位小写十六进制字符串 */
export class Md5Util {
  static async md5Hex(text: string): Promise<string> {
    const md: cryptoFramework.Md = cryptoFramework.createMd('MD5');
    const encoder = new util.TextEncoder();
    const bytes: Uint8Array = encoder.encodeInto(text);
    await md.update({ data: bytes });
    const digest = await md.digest();
    return Md5Util.toHex(digest.data);
  }

  private static toHex(bytes: Uint8Array): string {
    let result = '';
    for (let i = 0; i < bytes.length; i++) {
      const b: number = bytes[i];
      const hi: number = (b >> 4) & 0x0F;
      const lo: number = b & 0x0F;
      result += Md5Util.HEX_CHARS.charAt(hi) + Md5Util.HEX_CHARS.charAt(lo);
    }
    return result;
  }

  private static readonly HEX_CHARS: string = '0123456789abcdef';
}
