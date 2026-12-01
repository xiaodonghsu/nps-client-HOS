/**
 * 服务端下发的新连接 Link 信息（JSON）：
 * {"ConnType":"tcp","Host":"127.0.0.1:8080","Crypt":false,"Compress":false,
 *  "LocalProxy":false,"RemoteAddr":"...","Option":{"Timeout":5000000000}}
 * Timeout 为纳秒。
 */
interface LinkOptionRaw {
  Timeout?: number;
}

interface LinkRaw {
  ConnType?: string;
  Host?: string;
  Crypt?: boolean;
  Compress?: boolean;
  LocalProxy?: boolean;
  RemoteAddr?: string;
  Option?: LinkOptionRaw;
}

export class LinkInfo {
  connType: string = 'tcp';
  host: string = '';
  crypt: boolean = false;
  compress: boolean = false;
  localProxy: boolean = false;
  remoteAddr: string = '';
  /** 拨号目标超时（毫秒），默认 5s */
  dialTimeoutMs: number = 5000;

  static parse(jsonText: string): LinkInfo | null {
    try {
      const raw: LinkRaw = JSON.parse(jsonText) as LinkRaw;
      const link: LinkInfo = new LinkInfo();
      if (typeof raw.ConnType === 'string') {
        link.connType = raw.ConnType;
      }
      if (typeof raw.Host === 'string') {
        link.host = raw.Host;
      }
      if (typeof raw.Crypt === 'boolean') {
        link.crypt = raw.Crypt;
      }
      if (typeof raw.Compress === 'boolean') {
        link.compress = raw.Compress;
      }
      if (typeof raw.LocalProxy === 'boolean') {
        link.localProxy = raw.LocalProxy;
      }
      if (typeof raw.RemoteAddr === 'string') {
        link.remoteAddr = raw.RemoteAddr;
      }
      if (raw.Option !== undefined && raw.Option !== null && typeof raw.Option.Timeout === 'number') {
        const ms: number = Math.floor(raw.Option.Timeout / 1000000);
        if (ms > 0) {
          link.dialTimeoutMs = Math.min(ms, 60000);
        }
      }
      return link;
    } catch (e) {
      return null;
    }
  }
}
