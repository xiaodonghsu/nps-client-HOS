import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/** 客户端配置（单服务器档案），持久化到 preferences */
export class NpcConfig {
  serverAddr: string = '';
  bridgePort: number = 8024;
  vkey: string = '';
  /** 服务端 Web API 端点，例如 http://192.168.1.100:8080 */
  webApiUrl: string = '';
  /** 服务端管理员用户名（nps.conf 的 web_username） */
  webUsername: string = '';
  /** 服务端管理员密码（nps.conf 的 web_password） */
  webPassword: string = '';

  /** 返回 '' 表示校验通过，否则为错误提示 */
  validate(): string {
    if (this.serverAddr.length === 0) {
      return '服务器地址不能为空';
    }
    if (this.bridgePort < 1 || this.bridgePort > 65535) {
      return '桥接端口需在 1~65535 之间';
    }
    if (this.vkey.length === 0) {
      return '客户端密钥(vkey)不能为空';
    }
    return '';
  }

  static async load(context: common.Context): Promise<NpcConfig> {
    const cfg: NpcConfig = new NpcConfig();
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(context, 'npc_config');
      const addr: preferences.ValueType = await prefs.get('serverAddr', '');
      if (typeof addr === 'string') {
        cfg.serverAddr = addr;
      }
      const port: preferences.ValueType = await prefs.get('bridgePort', 8024);
      if (typeof port === 'number') {
        cfg.bridgePort = port;
      }
      const vkey: preferences.ValueType = await prefs.get('vkey', '');
      if (typeof vkey === 'string') {
        cfg.vkey = vkey;
      }
      const webApiUrl: preferences.ValueType = await prefs.get('webApiUrl', '');
      if (typeof webApiUrl === 'string') {
        cfg.webApiUrl = webApiUrl;
      }
      const webUsername: preferences.ValueType = await prefs.get('webUsername', '');
      if (typeof webUsername === 'string') {
        cfg.webUsername = webUsername;
      }
      const webPassword: preferences.ValueType = await prefs.get('webPassword', '');
      if (typeof webPassword === 'string') {
        cfg.webPassword = webPassword;
      }
    } catch (e) {
      // 首次运行无配置，忽略
    }
    return cfg;
  }

  async save(context: common.Context): Promise<void> {
    const prefs: preferences.Preferences = await preferences.getPreferences(context, 'npc_config');
    await prefs.put('serverAddr', this.serverAddr);
    await prefs.put('bridgePort', this.bridgePort);
    await prefs.put('vkey', this.vkey);
    await prefs.put('webApiUrl', this.webApiUrl);
    await prefs.put('webUsername', this.webUsername);
    await prefs.put('webPassword', this.webPassword);
    await prefs.flush();
  }
}
