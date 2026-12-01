import { router } from '@kit.ArkUI';
import { NpcService } from '../npc/NpcService';
import { NpsWebApi, TunnelListResult } from '../npsweb/NpsWebApi';
import { NpsWebClient, NpsWebTunnel, NpsClientEditData, npsFormatBytes } from '../npsweb/NpsWebModels';
import { TunnelDetailParams } from './TunnelDetail';

export interface ClientDetailParams {
  id: number;
  add: boolean;
}

@Entry
@ComponentV2
struct ClientDetail {
  @Local isAdd: boolean = false;
  @Local clientId: number = 0;
  @Local client: NpsWebClient | null = null;
  @Local tunnels: NpsWebTunnel[] = [];
  @Local loading: boolean = false;
  @Local saving: boolean = false;
  @Local loadError: string = '';
  @Local fRemark: string = '';
  @Local fVkey: string = '';
  @Local fU: string = '';
  @Local fP: string = '';
  @Local fWebUser: string = '';
  @Local fWebPass: string = '';
  @Local fCompress: boolean = false;
  @Local fCrypt: boolean = false;
  @Local fConfigConnAllow: boolean = false;
  @Local fRateLimit: string = '';
  @Local fFlowLimit: string = '';
  @Local fMaxConn: string = '';
  @Local fMaxTunnel: string = '';
  @Local actionsOpen: boolean = false;
  private api: NpsWebApi | null = null;

  aboutToAppear(): void {
    this.api = NpsWebApi.getShared(NpcService.getInstance().getConfig());
    const params: ClientDetailParams = router.getParams() as ClientDetailParams;
    if (params !== null && params !== undefined) {
      this.clientId = params.id;
      this.isAdd = params.add;
    }
    if (!this.isAdd) {
      this.load();
    }
  }

  async load(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null) {
      return;
    }
    if (this.clientId <= 0) {
      this.loadError = '参数错误';
      return;
    }
    this.loading = true;
    this.loadError = '';
    try {
      const c: NpsWebClient | null = await api.getClient(this.clientId);
      if (c === null) {
        this.loadError = '客户端不存在';
      } else {
        this.client = c;
        this.fillForm(c);
        const tunnels: TunnelListResult = await api.getTunnelList(this.clientId, '', '', 0, 100);
        this.tunnels = tunnels.items;
      }
    } catch (e) {
      const err: Error = e as Error;
      this.loadError = err.message.length > 0 ? err.message : '加载失败';
    }
    this.loading = false;
  }

  fillForm(c: NpsWebClient): void {
    this.fRemark = c.remark;
    this.fVkey = c.verifyKey;
    this.fU = c.cnfU;
    this.fP = c.cnfP;
    this.fWebUser = c.webUsername;
    this.fWebPass = c.webPassword;
    this.fCompress = c.compress;
    this.fCrypt = c.crypt;
    this.fConfigConnAllow = c.configConnAllow;
    this.fRateLimit = c.rateLimit > 0 ? `${c.rateLimit}` : '';
    this.fFlowLimit = c.flowLimit > 0 ? `${c.flowLimit}` : '';
    this.fMaxConn = c.maxConn > 0 ? `${c.maxConn}` : '';
    this.fMaxTunnel = c.maxTunnel > 0 ? `${c.maxTunnel}` : '';
  }

  private parseNumberField(text: string): number {
    const t: string = text.trim();
    if (t.length === 0) {
      return 0;
    }
    const n: number = Number.parseInt(t, 10);
    return Number.isNaN(n) ? -1 : n;
  }

  async save(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null || this.saving) {
      return;
    }
    const rateLimit: number = this.parseNumberField(this.fRateLimit);
    const flowLimit: number = this.parseNumberField(this.fFlowLimit);
    const maxConn: number = this.parseNumberField(this.fMaxConn);
    const maxTunnel: number = this.parseNumberField(this.fMaxTunnel);
    if (rateLimit < 0 || flowLimit < 0 || maxConn < 0 || maxTunnel < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '限制项需为数字，留空表示不限制', duration: 3000 });
      return;
    }
    const data: NpsClientEditData = new NpsClientEditData();
    data.vkey = this.fVkey.trim();
    data.remark = this.fRemark.trim();
    data.u = this.fU;
    data.p = this.fP;
    data.webUsername = this.fWebUser;
    data.webPassword = this.fWebPass;
    data.compress = this.fCompress;
    data.crypt = this.fCrypt;
    data.configConnAllow = this.fConfigConnAllow;
    data.rateLimit = rateLimit;
    data.flowLimit = flowLimit;
    data.maxConn = maxConn;
    data.maxTunnel = maxTunnel;
    this.saving = true;
    try {
      if (this.isAdd) {
        const msg: string = await api.addClient(data);
        this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
        router.back();
      } else {
        const msg: string = await api.editClient(this.clientId, data);
        this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
        await this.load();
      }
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    this.saving = false;
  }

  async toggleStatus(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    const c: NpsWebClient | null = this.client;
    if (api === null || c === null || this.saving) {
      return;
    }
    this.saving = true;
    try {
      await api.changeClientStatus(this.clientId, !c.status);
      this.getUIContext().getPromptAction().showToast({ message: '操作成功', duration: 1500 });
      await this.load();
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    this.saving = false;
  }

  confirmDelete(): void {
    const c: NpsWebClient | null = this.client;
    if (c === null) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '删除客户端',
      message: `将删除客户端 #${c.id}（${c.displayName()}），其下所有隧道也会一并删除，确定吗？`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#FF6B6B',
        action: (): void => {
          this.doDelete();
        }
      }
    });
  }

  async doDelete(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null || this.saving) {
      return;
    }
    this.saving = true;
    try {
      const msg: string = await api.deleteClient(this.clientId);
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
      router.back();
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    this.saving = false;
  }

  openTunnel(id: number): void {
    const params: TunnelDetailParams = { id: id, add: false, clientId: 0, type: '' };
    router.pushUrl({ url: 'pages/TunnelDetail', params: params });
  }

  addTunnelForClient(): void {
    const params: TunnelDetailParams = { id: 0, add: true, clientId: this.clientId, type: 'tcp' };
    router.pushUrl({ url: 'pages/TunnelDetail', params: params });
  }

  statusText(): string {
    const c: NpsWebClient | null = this.client;
    if (c === null) {
      return '--';
    }
    if (!c.status) {
      return '已禁用';
    }
    return c.isConnect ? '在线' : '离线';
  }

  statusColor(): string {
    const c: NpsWebClient | null = this.client;
    if (c === null) {
      return '#78909C';
    }
    if (!c.status) {
      return '#FFB74D';
    }
    return c.isConnect ? '#A5D6A7' : '#78909C';
  }

  addrText(): string {
    const c: NpsWebClient | null = this.client;
    return c !== null && c.addr.length > 0 ? c.addr : '--';
  }

  flowText(kind: string): string {
    const c: NpsWebClient | null = this.client;
    if (c === null) {
      return '0 B';
    }
    return kind === 'in' ? npsFormatBytes(c.inletFlow) : npsFormatBytes(c.exportFlow);
  }

  toggleButtonText(): string {
    const c: NpsWebClient | null = this.client;
    return c !== null && c.status ? '禁用客户端' : '启用客户端';
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(16)
          .fontColor('#90CAF9')
          .onClick(() => {
            router.back();
          })
        Blank()
        Text(this.isAdd ? '新增客户端' : `客户端 #${this.clientId}`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#ECEFF1')
        Blank()
        Button(this.saving ? '处理中' : '保存')
          .height(32)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#1565C0')
          .onClick(() => {
            this.save();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color('#90CAF9')
          Text('加载中...')
            .fontSize(13)
            .fontColor('#78909C')
            .margin({ top: 8 })
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .width('100%')
      } else {
        Scroll() {
          Column({ space: 16 }) {
            if (this.loadError.length > 0) {
              Column({ space: 8 }) {
                Text(this.loadError)
                  .fontSize(13)
                  .fontColor('#FF6B6B')
                  .textAlign(TextAlign.Center)
                Text('点击重试')
                  .fontSize(14)
                  .fontColor('#90CAF9')
                  .onClick(() => {
                    this.load();
                  })
              }
              .width('100%')
              .padding(16)
              .borderRadius(12)
              .backgroundColor('#1E262E')
              .alignItems(HorizontalAlign.Center)
            }

            Column({ space: 12 }) {
              Text('基本设置')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#ECEFF1')
                .width('100%')
              Column({ space: 6 }) {
                Text('备注')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fRemark, placeholder: '客户端备注' })
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#151B21')
                  .onChange((value: string) => {
                    this.fRemark = value;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('客户端密钥 (vkey)')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fVkey, placeholder: this.isAdd ? '留空则由服务端自动生成' : '' })
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#151B21')
                  .onChange((value: string) => {
                    this.fVkey = value;
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('#1E262E')

            Column({ space: 4 }) {
              Text('连接选项')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#ECEFF1')
                .width('100%')
              Row() {
                Text('允许配置文件模式连接')
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.fConfigConnAllow })
                  .selectedColor('#1565C0')
                  .onChange((isOn: boolean) => {
                    this.fConfigConnAllow = isOn;
                  })
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })

              Row() {
                Text('压缩 (compress)')
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.fCompress })
                  .selectedColor('#1565C0')
                  .onChange((isOn: boolean) => {
                    this.fCompress = isOn;
                  })
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })

              Row() {
                Text('加密 (crypt)')
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.fCrypt })
                  .selectedColor('#1565C0')
                  .onChange((isOn: boolean) => {
                    this.fCrypt = isOn;
                  })
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })
              Text('提示：当前客户端应用仅支持 TCP 隧道，新客户端建议保持压缩与加密关闭。')
                .fontSize(12)
                .fontColor('#546E7A')
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('#1E262E')

            Column({ space: 12 }) {
              Text('认证')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#ECEFF1')
                .width('100%')
              Column({ space: 6 }) {
                Text('Basic 认证用户名 (u)')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fU, placeholder: '代理访问认证用户名，可留空' })
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#151B21')
                  .onChange((value: string) => {
                    this.fU = value;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('Basic 认证密码 (p)')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fP, placeholder: '代理访问认证密码，可留空' })
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#151B21')
                  .type(InputType.Password)
                  .showPasswordIcon(true)
                  .onChange((value: string) => {
                    this.fP = value;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('Web 登录用户名')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fWebUser, placeholder: '该客户端的 Web 登录用户名，可留空' })
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#151B21')
                  .onChange((value: string) => {
                    this.fWebUser = value;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('Web 登录密码')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fWebPass, placeholder: '该客户端的 Web 登录密码，可留空' })
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#151B21')
                  .type(InputType.Password)
                  .showPasswordIcon(true)
                  .onChange((value: string) => {
                    this.fWebPass = value;
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('#1E262E')

            Column({ space: 12 }) {
              Text('连接与限制')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#ECEFF1')
                .width('100%')
              Row({ space: 12 }) {
                Column({ space: 6 }) {
                  Text('带宽限制 KB/s')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fRateLimit, placeholder: '不限' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .type(InputType.Number)
                    .onChange((value: string) => {
                      this.fRateLimit = value;
                    })
                }
                .layoutWeight(1)

                Column({ space: 6 }) {
                  Text('流量限制 M')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fFlowLimit, placeholder: '不限' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .type(InputType.Number)
                    .onChange((value: string) => {
                      this.fFlowLimit = value;
                    })
                }
                .layoutWeight(1)
              }
              .width('100%')

              Row({ space: 12 }) {
                Column({ space: 6 }) {
                  Text('最大连接数')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fMaxConn, placeholder: '不限' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .type(InputType.Number)
                    .onChange((value: string) => {
                      this.fMaxConn = value;
                    })
                }
                .layoutWeight(1)

                Column({ space: 6 }) {
                  Text('最大隧道数')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fMaxTunnel, placeholder: '不限' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .type(InputType.Number)
                    .onChange((value: string) => {
                      this.fMaxTunnel = value;
                    })
                }
                .layoutWeight(1)
              }
              .width('100%')
              Text('留空或 0 表示不限制。')
                .fontSize(12)
                .fontColor('#546E7A')
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('#1E262E')

            if (!this.isAdd && this.client !== null) {
              Column({ space: 10 }) {
                Row() {
                  Text(`状态`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#ECEFF1')
                    .layoutWeight(1)
                  Text(this.statusText())
                    .fontSize(14)
                    .fontColor(this.statusColor())
                }
                .width('100%')

                Row() {
                  Text('来源地址')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(this.addrText())
                    .fontSize(13)
                    .fontColor('#ECEFF1')
                }
                .width('100%')

                Row() {
                  Text('入口流量')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(this.flowText('in'))
                    .fontSize(13)
                    .fontColor('#ECEFF1')
                }
                .width('100%')

                Row() {
                  Text('出口流量')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(this.flowText('out'))
                    .fontSize(13)
                    .fontColor('#ECEFF1')
                }
                .width('100%')

                Row() {
                  Text('客户端版本')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(this.client !== null && this.client.version.length > 0 ? this.client.version : '--')
                    .fontSize(13)
                    .fontColor('#ECEFF1')
                }
                .width('100%')
              }
              .width('100%')
              .padding(16)
              .borderRadius(12)
              .backgroundColor('#1E262E')
            }

            if (!this.isAdd) {
              Column({ space: 10 }) {
                Row() {
                  Text(`隧道 (${this.tunnels.length})`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#ECEFF1')
                    .layoutWeight(1)
                  Text('+ 新增隧道')
                    .fontSize(13)
                    .fontColor('#90CAF9')
                    .onClick(() => {
                      this.addTunnelForClient();
                    })
                }
                .width('100%')

                if (this.tunnels.length === 0) {
                  Text('该客户端暂无隧道')
                    .fontSize(13)
                    .fontColor('#546E7A')
                    .width('100%')
                } else {
                  ForEach(this.tunnels, (item: NpsWebTunnel) => {
                    Row({ space: 8 }) {
                      Text(item.mode)
                        .fontSize(11)
                        .fontWeight(FontWeight.Bold)
                        .fontColor('#0D1117')
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(4)
                        .backgroundColor('#90CAF9')
                      Column({ space: 2 }) {
                        Text(item.displayName())
                          .fontSize(14)
                          .fontColor('#ECEFF1')
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(item.isP2pLike() ? `密钥 ${item.password}` : `端口 :${item.port}  目标 ${item.target}`)
                          .fontSize(12)
                          .fontColor('#78909C')
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)
                      Text(item.runStatus ? '运行中' : (item.status ? '已启用' : '已停用'))
                        .fontSize(12)
                        .fontColor(item.runStatus ? '#A5D6A7' : '#78909C')
                    }
                    .width('100%')
                    .padding({ top: 8, bottom: 8 })
                    .onClick(() => {
                      this.openTunnel(item.id);
                    })
                  }, (item: NpsWebTunnel) => `${item.id}`)
                }
              }
              .width('100%')
              .padding(16)
              .borderRadius(12)
              .backgroundColor('#1E262E')
            }

            Button(this.isAdd ? '创建客户端' : '保存修改')
              .width('100%')
              .height(48)
              .fontSize(17)
              .fontColor('#FFFFFF')
              .backgroundColor('#1565C0')
              .onClick(() => {
                this.save();
              })

            if (!this.isAdd && this.client !== null) {
              Column({ space: 12 }) {
                Button('··· 更多操作')
                  .width('100%')
                  .height(44)
                  .fontSize(15)
                  .fontColor('#ECEFF1')
                  .backgroundColor('#37474F')
                  .onClick(() => {
                    this.actionsOpen = !this.actionsOpen;
                  })
                if (this.actionsOpen) {
                  Row({ space: 12 }) {
                    Button(this.toggleButtonText())
                      .layoutWeight(1)
                      .height(44)
                      .fontSize(15)
                      .fontColor('#ECEFF1')
                      .backgroundColor('#37474F')
                      .onClick(() => {
                        this.toggleStatus();
                      })
                    Button('删除客户端')
                      .layoutWeight(1)
                      .height(44)
                      .fontSize(15)
                      .fontColor('#FFFFFF')
                      .backgroundColor('#C62828')
                      .onClick(() => {
                        this.confirmDelete();
                      })
                  }
                  .width('100%')
                }
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 32 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0D1117')
  }
}
