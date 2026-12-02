/**
 * nps 服务端 WebAPI 的数据模型。
 * 服务端为 Go 实现，JSON 字段为导出字段名（PascalCase，无 json tag），
 * 解析遵循项目惯例：Raw 接口 + 静态 parse + typeof 逐字段校验。
 */

interface FlowRaw {
  ExportFlow?: number;
  InletFlow?: number;
  FlowLimit?: number;
}

interface CnfRaw {
  U?: string;
  P?: string;
  Compress?: boolean;
  Crypt?: boolean;
}

export interface ClientRaw {
  Cnf?: CnfRaw | null;
  Id?: number;
  VerifyKey?: string;
  Addr?: string;
  Remark?: string;
  Status?: boolean;
  IsConnect?: boolean;
  RateLimit?: number;
  Flow?: FlowRaw | null;
  MaxConn?: number;
  NowConn?: number;
  WebUserName?: string;
  WebPassword?: string;
  ConfigConnAllow?: boolean;
  MaxTunnelNum?: number;
  Version?: string;
}

interface TargetRaw {
  TargetStr?: string;
}

export interface TunnelRaw {
  Id?: number;
  Port?: number;
  ServerIp?: string;
  Mode?: string;
  Status?: boolean;
  RunStatus?: boolean;
  Client?: ClientRaw | null;
  Password?: string;
  Remark?: string;
  LocalPath?: string;
  StripPre?: string;
  Target?: TargetRaw | null;
  Flow?: FlowRaw | null;
}

export class NpsWebClient {
  id: number = 0;
  verifyKey: string = '';
  remark: string = '';
  addr: string = '';
  /** 是否允许连接 */
  status: boolean = true;
  /** 当前是否在线 */
  isConnect: boolean = false;
  cnfU: string = '';
  cnfP: string = '';
  compress: boolean = false;
  crypt: boolean = false;
  configConnAllow: boolean = false;
  webUsername: string = '';
  webPassword: string = '';
  rateLimit: number = 0;
  flowLimit: number = 0;
  maxConn: number = 0;
  maxTunnel: number = 0;
  nowConn: number = 0;
  inletFlow: number = 0;
  exportFlow: number = 0;
  version: string = '';

  static parse(raw: ClientRaw): NpsWebClient {
    const c: NpsWebClient = new NpsWebClient();
    if (typeof raw.Id === 'number') {
      c.id = raw.Id;
    }
    if (typeof raw.VerifyKey === 'string') {
      c.verifyKey = raw.VerifyKey;
    }
    if (typeof raw.Remark === 'string') {
      c.remark = decodeHtmlEntities(raw.Remark);
    }
    if (typeof raw.Addr === 'string') {
      c.addr = raw.Addr;
    }
    if (typeof raw.Status === 'boolean') {
      c.status = raw.Status;
    }
    if (typeof raw.IsConnect === 'boolean') {
      c.isConnect = raw.IsConnect;
    }
    if (raw.Cnf !== undefined && raw.Cnf !== null) {
      if (typeof raw.Cnf.U === 'string') {
        c.cnfU = raw.Cnf.U;
      }
      if (typeof raw.Cnf.P === 'string') {
        c.cnfP = raw.Cnf.P;
      }
      if (typeof raw.Cnf.Compress === 'boolean') {
        c.compress = raw.Cnf.Compress;
      }
      if (typeof raw.Cnf.Crypt === 'boolean') {
        c.crypt = raw.Cnf.Crypt;
      }
    }
    if (typeof raw.WebUserName === 'string') {
      c.webUsername = raw.WebUserName;
    }
    if (typeof raw.WebPassword === 'string') {
      c.webPassword = raw.WebPassword;
    }
    if (typeof raw.ConfigConnAllow === 'boolean') {
      c.configConnAllow = raw.ConfigConnAllow;
    }
    if (typeof raw.RateLimit === 'number') {
      c.rateLimit = raw.RateLimit;
    }
    if (typeof raw.MaxConn === 'number') {
      c.maxConn = raw.MaxConn;
    }
    if (typeof raw.MaxTunnelNum === 'number') {
      c.maxTunnel = raw.MaxTunnelNum;
    }
    if (typeof raw.NowConn === 'number') {
      c.nowConn = raw.NowConn;
    }
    if (typeof raw.Version === 'string') {
      c.version = raw.Version;
    }
    if (raw.Flow !== undefined && raw.Flow !== null) {
      if (typeof raw.Flow.InletFlow === 'number') {
        c.inletFlow = raw.Flow.InletFlow;
      }
      if (typeof raw.Flow.ExportFlow === 'number') {
        c.exportFlow = raw.Flow.ExportFlow;
      }
      if (typeof raw.Flow.FlowLimit === 'number') {
        c.flowLimit = raw.Flow.FlowLimit;
      }
    }
    return c;
  }

  displayName(): string {
    return this.remark.length > 0 ? this.remark : `客户端 #${this.id}`;
  }
}

export class NpsWebTunnel {
  id: number = 0;
  port: number = 0;
  serverIp: string = '';
  mode: string = 'tcp';
  /** 是否启用（关闭后隧道停止工作） */
  status: boolean = true;
  /** 是否正在运行 */
  runStatus: boolean = false;
  password: string = '';
  remark: string = '';
  target: string = '';
  localPath: string = '';
  stripPre: string = '';
  clientId: number = 0;
  clientRemark: string = '';
  clientIsConnect: boolean = false;
  clientVkey: string = '';
  inletFlow: number = 0;
  exportFlow: number = 0;

  static parse(raw: TunnelRaw): NpsWebTunnel {
    const t: NpsWebTunnel = new NpsWebTunnel();
    if (typeof raw.Id === 'number') {
      t.id = raw.Id;
    }
    if (typeof raw.Port === 'number') {
      t.port = raw.Port;
    }
    if (typeof raw.ServerIp === 'string') {
      t.serverIp = raw.ServerIp;
    }
    if (typeof raw.Mode === 'string') {
      t.mode = raw.Mode;
    }
    if (typeof raw.Status === 'boolean') {
      t.status = raw.Status;
    }
    if (typeof raw.RunStatus === 'boolean') {
      t.runStatus = raw.RunStatus;
    }
    if (typeof raw.Password === 'string') {
      t.password = raw.Password;
    }
    if (typeof raw.Remark === 'string') {
      t.remark = decodeHtmlEntities(raw.Remark);
    }
    if (typeof raw.LocalPath === 'string') {
      t.localPath = raw.LocalPath;
    }
    if (typeof raw.StripPre === 'string') {
      t.stripPre = raw.StripPre;
    }
    if (raw.Target !== undefined && raw.Target !== null && typeof raw.Target.TargetStr === 'string') {
      t.target = raw.Target.TargetStr;
    }
    if (raw.Flow !== undefined && raw.Flow !== null) {
      if (typeof raw.Flow.InletFlow === 'number') {
        t.inletFlow = raw.Flow.InletFlow;
      }
      if (typeof raw.Flow.ExportFlow === 'number') {
        t.exportFlow = raw.Flow.ExportFlow;
      }
    }
    if (raw.Client !== undefined && raw.Client !== null) {
      if (typeof raw.Client.Id === 'number') {
        t.clientId = raw.Client.Id;
      }
      if (typeof raw.Client.Remark === 'string') {
        t.clientRemark = decodeHtmlEntities(raw.Client.Remark);
      }
      if (typeof raw.Client.IsConnect === 'boolean') {
        t.clientIsConnect = raw.Client.IsConnect;
      }
      if (typeof raw.Client.VerifyKey === 'string') {
        t.clientVkey = raw.Client.VerifyKey;
      }
    }
    return t;
  }

  displayName(): string {
    return this.remark.length > 0 ? this.remark : `${this.mode} :${this.port}`;
  }

  isP2pLike(): boolean {
    return this.mode === 'secret' || this.mode === 'p2p';
  }
}

export function npsFormatBytes(bytes: number): string {
  if (bytes < 1024) {
    return `${bytes} B`;
  }
  if (bytes < 1024 * 1024) {
    return `${(bytes / 1024).toFixed(1)} KB`;
  }
  if (bytes < 1024 * 1024 * 1024) {
    return `${(bytes / 1024 / 1024).toFixed(2)} MB`;
  }
  return `${(bytes / 1024 / 1024 / 1024).toFixed(2)} GB`;
}

export const TUNNEL_MODES: string[] = ['tcp', 'udp', 'socks5', 'httpProxy', 'secret', 'p2p'];

function formField(key: string, value: string): string {
  return `&${encodeURIComponent(key)}=${encodeURIComponent(value)}`;
}

/**
 * 服务端返回的备注等文本可能经过 HTML 转义（如 Adone&#39;s X5），
 * 解码后再交给界面展示。&amp; 必须最后处理，避免二次解码。
 */
function decodeHtmlEntities(s: string): string {
  let r: string = s;
  r = r.replace(/&#39;/g, "'");
  r = r.replace(/&#34;/g, '"');
  r = r.replace(/&quot;/g, '"');
  r = r.replace(/&lt;/g, '<');
  r = r.replace(/&gt;/g, '>');
  r = r.replace(/&amp;/g, '&');
  return r;
}

/** 客户端新增/修改的表单数据，字段与服务端 /client/add、/client/edit 参数一一对应 */
export class NpsClientEditData {
  vkey: string = '';
  remark: string = '';
  u: string = '';
  p: string = '';
  webUsername: string = '';
  webPassword: string = '';
  compress: boolean = false;
  crypt: boolean = false;
  configConnAllow: boolean = false;
  rateLimit: number = 0;
  flowLimit: number = 0;
  maxConn: number = 0;
  maxTunnel: number = 0;

  toForm(): string {
    let form: string = '';
    form += formField('vkey', this.vkey);
    form += formField('remark', this.remark);
    form += formField('u', this.u);
    form += formField('p', this.p);
    form += formField('web_username', this.webUsername);
    form += formField('web_password', this.webPassword);
    form += formField('compress', this.compress ? '1' : '0');
    form += formField('crypt', this.crypt ? '1' : '0');
    form += formField('config_conn_allow', this.configConnAllow ? '1' : '0');
    form += formField('rate_limit', `${this.rateLimit}`);
    form += formField('flow_limit', `${this.flowLimit}`);
    form += formField('max_conn', `${this.maxConn}`);
    form += formField('max_tunnel', `${this.maxTunnel}`);
    return form.length > 0 ? form.substring(1) : form;
  }
}

/** 隧道新增/修改的表单数据，字段与服务端 /index/add、/index/edit 参数一一对应 */
export class NpsTunnelEditData {
  mode: string = 'tcp';
  remark: string = '';
  port: number = 0;
  target: string = '';
  password: string = '';
  clientId: number = 0;
  serverIp: string = '';
  localPath: string = '';
  stripPre: string = '';

  toForm(): string {
    let form: string = '';
    form += formField('type', this.mode);
    form += formField('remark', this.remark);
    form += formField('port', `${this.port}`);
    form += formField('target', this.target);
    form += formField('password', this.password);
    form += formField('client_id', `${this.clientId}`);
    form += formField('server_ip', this.serverIp);
    form += formField('local_path', this.localPath);
    form += formField('strip_pre', this.stripPre);
    return form.length > 0 ? form.substring(1) : form;
  }
}
