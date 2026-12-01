import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { NpcConfig } from '../npc/NpcConfig';
import { NpsWebClient, NpsWebTunnel, NpsClientEditData, NpsTunnelEditData, ClientRaw, TunnelRaw } from './NpsWebModels';

interface StatusRespRaw {
  status?: number;
  msg?: string;
}

interface ClientListRespRaw {
  rows?: ClientRaw[] | null;
  total?: number;
}

interface TunnelListRespRaw {
  rows?: TunnelRaw[] | null;
  total?: number;
}

interface SingleClientRespRaw {
  code?: number;
  data?: ClientRaw | null;
}

interface SingleTunnelRespRaw {
  code?: number;
  data?: TunnelRaw | null;
}

export class ClientListResult {
  items: NpsWebClient[] = [];
  total: number = 0;
}

export class TunnelListResult {
  items: NpsWebTunnel[] = [];
  total: number = 0;
}

class NpsWebResponse {
  code: number = 0;
  body: string = '';

  constructor(code: number, body: string) {
    this.code = code;
    this.body = body;
  }
}

/**
 * nps 服务端 WebAPI 客户端：
 * 通过 /login/verify 获取会话 Cookie（beego session），
 * 之后所有请求携带 Cookie，遇到 302/HTML 响应时自动重新登录并重试一次。
 */
export class NpsWebApi {
  private static shared: NpsWebApi | null = null;

  static normalizeBaseUrl(rawUrl: string): string {
    let url: string = rawUrl.trim();
    if (url.length === 0) {
      return '';
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = `http://${url}`;
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /** 服务端管理配置是否完整（端点与管理员用户名必填） */
  static isConfigured(cfg: NpcConfig): boolean {
    return NpsWebApi.normalizeBaseUrl(cfg.webApiUrl).length > 0 && cfg.webUsername.trim().length > 0;
  }

  /** 按当前配置获取共享实例；配置变化时重建并重新登录 */
  static getShared(cfg: NpcConfig): NpsWebApi {
    const baseUrl: string = NpsWebApi.normalizeBaseUrl(cfg.webApiUrl);
    const username: string = cfg.webUsername.trim();
    const password: string = cfg.webPassword;
    const existing: NpsWebApi | null = NpsWebApi.shared;
    if (existing !== null && existing.baseUrl === baseUrl && existing.username === username
      && existing.password === password) {
      return existing;
    }
    NpsWebApi.shared = new NpsWebApi(baseUrl, username, password);
    return NpsWebApi.shared;
  }

  readonly baseUrl: string;
  readonly username: string;
  readonly password: string;
  private cookie: string = '';

  constructor(baseUrl: string, username: string, password: string) {
    this.baseUrl = baseUrl;
    this.username = username;
    this.password = password;
  }

  private async login(): Promise<void> {
    let form: string = '';
    form += `username=${encodeURIComponent(this.username)}`;
    form += `&password=${encodeURIComponent(this.password)}`;
    const resp: NpsWebResponse = await this.postForm('/login/verify', form, false);
    const raw: StatusRespRaw = JSON.parse(resp.body) as StatusRespRaw;
    if (raw.status !== 1) {
      const msg: string = typeof raw.msg === 'string' ? raw.msg : '';
      throw new Error(msg.length > 0 ? `登录失败：${msg}` : '登录失败：请检查管理员账号配置');
    }
  }

  private async request(path: string, form: string): Promise<string> {
    if (this.cookie.length === 0) {
      await this.login();
    }
    let resp: NpsWebResponse = await this.postForm(path, form, true);
    if (this.isAuthLost(resp)) {
      this.cookie = '';
      await this.login();
      resp = await this.postForm(path, form, true);
      if (this.isAuthLost(resp)) {
        throw new Error('登录状态失效，请检查服务端配置');
      }
    }
    if (resp.code < 200 || resp.code >= 300) {
      throw new Error(`服务端返回 HTTP ${resp.code}`);
    }
    return resp.body;
  }

  private isAuthLost(resp: NpsWebResponse): boolean {
    if (resp.code >= 300 && resp.code < 400) {
      return true;
    }
    const text: string = resp.body.trim();
    if (text.length === 0) {
      return true;
    }
    const lower: string = text.substring(0, 24).toLowerCase();
    return lower.startsWith('<!doctype') || lower.startsWith('<html');
  }

  private async postForm(path: string, form: string, withCookie: boolean): Promise<NpsWebResponse> {
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const header: Record<string, string> = {
        'Content-Type': 'application/x-www-form-urlencoded'
      };
      if (withCookie && this.cookie.length > 0) {
        header['Cookie'] = this.cookie;
      }
      const response: http.HttpResponse = await httpRequest.request(`${this.baseUrl}${path}`, {
        method: http.RequestMethod.POST,
        header: header,
        extraData: form,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 8000,
        readTimeout: 20000,
        usingProxy: false
      });
      this.captureCookie(response.header);
      const body: string = typeof response.result === 'string' ? response.result : '';
      return new NpsWebResponse(response.responseCode, body);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      throw new Error(`无法连接服务端（${err.code}）：${err.message}`);
    } finally {
      httpRequest.destroy();
    }
  }

  private captureCookie(header: Object): void {
    const parts: string[] = [];
    try {
      const rawHeader: Record<string, Object> = JSON.parse(JSON.stringify(header)) as Record<string, Object>;
      const value: Object | undefined = rawHeader['set-cookie'];
      if (typeof value === 'string') {
        parts.push(value);
      } else if (Array.isArray(value)) {
        const arr: Object[] = value;
        for (const item of arr) {
          if (typeof item === 'string') {
            parts.push(item);
          }
        }
      }
    } catch (e) {
      return;
    }
    if (parts.length === 0) {
      return;
    }
    const pairs: string[] = [];
    for (const part of parts) {
      const seg: string = part.split(';')[0].trim();
      if (seg.length > 0) {
        pairs.push(seg);
      }
    }
    if (pairs.length > 0) {
      this.cookie = pairs.join('; ');
    }
  }

  private static statusMessage(body: string, successText: string): string {
    const raw: StatusRespRaw = JSON.parse(body) as StatusRespRaw;
    if (raw.status !== 1) {
      const msg: string = typeof raw.msg === 'string' ? raw.msg : '';
      throw new Error(msg.length > 0 ? `操作失败：${msg}` : '操作失败');
    }
    return typeof raw.msg === 'string' && raw.msg.length > 0 ? raw.msg : successText;
  }

  async getClientList(search: string, offset: number, limit: number): Promise<ClientListResult> {
    let form: string = '';
    form += `search=${encodeURIComponent(search)}`;
    form += `&offset=${offset}`;
    form += `&limit=${limit}`;
    const body: string = await this.request('/client/list', form);
    const raw: ClientListRespRaw = JSON.parse(body) as ClientListRespRaw;
    const result: ClientListResult = new ClientListResult();
    if (typeof raw.total === 'number') {
      result.total = raw.total;
    }
    if (Array.isArray(raw.rows)) {
      for (const row of raw.rows) {
        result.items.push(NpsWebClient.parse(row));
      }
    }
    return result;
  }

  async getClient(id: number): Promise<NpsWebClient | null> {
    const body: string = await this.request('/client/getclient', `id=${id}`);
    const raw: SingleClientRespRaw = JSON.parse(body) as SingleClientRespRaw;
    if (raw.code !== 1 || raw.data === null || raw.data === undefined) {
      return null;
    }
    return NpsWebClient.parse(raw.data);
  }

  async addClient(data: NpsClientEditData): Promise<string> {
    const body: string = await this.request('/client/add', data.toForm());
    return NpsWebApi.statusMessage(body, '创建成功');
  }

  async editClient(id: number, data: NpsClientEditData): Promise<string> {
    const body: string = await this.request('/client/edit', `id=${id}&${data.toForm()}`);
    return NpsWebApi.statusMessage(body, '保存成功');
  }

  async changeClientStatus(id: number, enable: boolean): Promise<string> {
    const form: string = `id=${id}&status=${enable ? 'true' : 'false'}`;
    const body: string = await this.request('/client/changestatus', form);
    return NpsWebApi.statusMessage(body, '操作成功');
  }

  async deleteClient(id: number): Promise<string> {
    const body: string = await this.request('/client/del', `id=${id}`);
    return NpsWebApi.statusMessage(body, '删除成功');
  }

  async getTunnelList(clientId: number, type: string, search: string, offset: number,
    limit: number): Promise<TunnelListResult> {
    let form: string = '';
    form += `client_id=${clientId}`;
    form += `&type=${encodeURIComponent(type)}`;
    form += `&search=${encodeURIComponent(search)}`;
    form += `&offset=${offset}`;
    form += `&limit=${limit}`;
    const body: string = await this.request('/index/gettunnel', form);
    const raw: TunnelListRespRaw = JSON.parse(body) as TunnelListRespRaw;
    const result: TunnelListResult = new TunnelListResult();
    if (typeof raw.total === 'number') {
      result.total = raw.total;
    }
    if (Array.isArray(raw.rows)) {
      for (const row of raw.rows) {
        result.items.push(NpsWebTunnel.parse(row));
      }
    }
    return result;
  }

  async getTunnel(id: number): Promise<NpsWebTunnel | null> {
    const body: string = await this.request('/index/getonetunnel', `id=${id}`);
    const raw: SingleTunnelRespRaw = JSON.parse(body) as SingleTunnelRespRaw;
    if (raw.code !== 1 || raw.data === null || raw.data === undefined) {
      return null;
    }
    return NpsWebTunnel.parse(raw.data);
  }

  async addTunnel(data: NpsTunnelEditData): Promise<string> {
    const body: string = await this.request('/index/add', data.toForm());
    return NpsWebApi.statusMessage(body, '创建成功');
  }

  async editTunnel(id: number, data: NpsTunnelEditData): Promise<string> {
    const body: string = await this.request('/index/edit', `id=${id}&${data.toForm()}`);
    return NpsWebApi.statusMessage(body, '保存成功');
  }

  async startTunnel(id: number): Promise<string> {
    const body: string = await this.request('/index/start', `id=${id}`);
    return NpsWebApi.statusMessage(body, '已启动');
  }

  async stopTunnel(id: number): Promise<string> {
    const body: string = await this.request('/index/stop', `id=${id}`);
    return NpsWebApi.statusMessage(body, '已停止');
  }

  async deleteTunnel(id: number): Promise<string> {
    const body: string = await this.request('/index/del', `id=${id}`);
    return NpsWebApi.statusMessage(body, '删除成功');
  }
}
