import { router } from '@kit.ArkUI';
import { NpcService } from '../npc/NpcService';
import { NpsWebApi, ClientListResult } from '../npsweb/NpsWebApi';
import { NpsWebClient, NpsWebTunnel, NpsTunnelEditData, npsFormatBytes } from '../npsweb/NpsWebModels';
import { ClientDetailParams } from './ClientDetail';

export interface TunnelDetailParams {
  id: number;
  add: boolean;
  clientId: number;
  type: string;
}

interface TunnelModeOption {
  mode: string;
  label: string;
  hint: string;
}

const MODE_OPTIONS: TunnelModeOption[] = [
  { mode: 'tcp', label: 'TCP 隧道', hint: '在服务端开放端口，将流量转发到客户端所在内网的目标地址。' },
  { mode: 'udp', label: 'UDP 隧道', hint: '在服务端开放 UDP 端口，将流量转发到客户端所在内网的目标地址。' },
  { mode: 'socks5', label: 'SOCKS5 代理', hint: '在服务端开启 SOCKS5 代理，出口为客户端所在网络。' },
  { mode: 'httpProxy', label: 'HTTP 代理', hint: '在服务端开启 HTTP 代理，出口为客户端所在网络。' },
  { mode: 'secret', label: '密钥隧道 (secret)', hint: '不占用服务端端口，访客使用相同密钥连接后访问内网目标。' },
  { mode: 'p2p', label: '点对点 (p2p)', hint: '不占用服务端端口，访客使用相同密钥与客户端建立点对点连接。' }
];

function modeNeedsPort(mode: string): boolean {
  return mode !== 'secret' && mode !== 'p2p';
}

function modeNeedsPassword(mode: string): boolean {
  return mode === 'secret' || mode === 'p2p';
}

function modeNeedsTarget(mode: string): boolean {
  return mode === 'tcp' || mode === 'udp' || mode === 'secret';
}

@Entry
@ComponentV2
struct TunnelDetail {
  @Local isAdd: boolean = false;
  @Local tunnelId: number = 0;
  @Local tunnel: NpsWebTunnel | null = null;
  @Local clientInfo: NpsWebClient | null = null;
  @Local clients: NpsWebClient[] = [];
  @Local modeIndex: number = 0;
  @Local clientIndex: number = 0;
  @Local loading: boolean = false;
  @Local saving: boolean = false;
  @Local loadError: string = '';
  @Local fRemark: string = '';
  @Local fPort: string = '';
  @Local fTarget: string = '';
  @Local fPassword: string = '';
  @Local actionsOpen: boolean = false;
  private presetClientId: number = 0;
  private api: NpsWebApi | null = null;

  aboutToAppear(): void {
    this.api = NpsWebApi.getShared(NpcService.getInstance().getConfig());
    const params: TunnelDetailParams = router.getParams() as TunnelDetailParams;
    if (params !== null && params !== undefined) {
      this.tunnelId = params.id;
      this.isAdd = params.add;
      this.presetClientId = params.clientId;
      if (params.type.length > 0) {
        const idx: number = MODE_OPTIONS.findIndex((opt: TunnelModeOption): boolean => opt.mode === params.type);
        if (idx >= 0) {
          this.modeIndex = idx;
        }
      }
    }
    this.loadClients();
    if (!this.isAdd) {
      this.load();
    }
  }

  async loadClients(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null) {
      return;
    }
    try {
      const result: ClientListResult = await api.getClientList('', 0, 100);
      this.clients = result.items;
      this.syncClientIndex();
    } catch (e) {
      this.loadError = '客户端列表加载失败，无法选择所属客户端';
    }
  }

  async load(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null) {
      return;
    }
    if (this.tunnelId <= 0) {
      this.loadError = '参数错误';
      return;
    }
    this.loading = true;
    this.loadError = '';
    try {
      const t: NpsWebTunnel | null = await api.getTunnel(this.tunnelId);
      if (t === null) {
        this.loadError = '隧道不存在';
      } else {
        this.tunnel = t;
        this.fillForm(t);
        this.syncClientIndex();
        const owner: NpsWebClient | null = await api.getClient(t.clientId);
        this.clientInfo = owner;
      }
    } catch (e) {
      const err: Error = e as Error;
      this.loadError = err.message.length > 0 ? err.message : '加载失败';
    }
    this.loading = false;
  }

  syncClientIndex(): void {
    const t: NpsWebTunnel | null = this.tunnel;
    const targetId: number = !this.isAdd && t !== null ? t.clientId : this.presetClientId;
    if (targetId <= 0) {
      return;
    }
    const idx: number = this.clients.findIndex((c: NpsWebClient): boolean => c.id === targetId);
    if (idx >= 0) {
      this.clientIndex = idx;
    }
  }

  fillForm(t: NpsWebTunnel): void {
    this.fRemark = t.remark;
    this.fPort = t.port > 0 ? `${t.port}` : '';
    this.fTarget = t.target;
    this.fPassword = t.password;
    const idx: number = MODE_OPTIONS.findIndex((opt: TunnelModeOption): boolean => opt.mode === t.mode);
    if (idx >= 0) {
      this.modeIndex = idx;
    }
  }

  currentMode(): string {
    if (this.modeIndex >= 0 && this.modeIndex < MODE_OPTIONS.length) {
      return MODE_OPTIONS[this.modeIndex].mode;
    }
    return 'tcp';
  }

  currentClientId(): number {
    if (this.clientIndex >= 0 && this.clientIndex < this.clients.length) {
      return this.clients[this.clientIndex].id;
    }
    return 0;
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
    const clientId: number = this.currentClientId();
    if (clientId <= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请选择所属客户端', duration: 3000 });
      return;
    }
    const mode: string = this.currentMode();
    const portNum: number = this.parseNumberField(this.fPort);
    if (portNum < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '服务端端口需为数字', duration: 3000 });
      return;
    }
    if (modeNeedsPort(mode) && (portNum < 1 || portNum > 65535)) {
      this.getUIContext().getPromptAction().showToast({ message: '服务端端口需在 1~65535 之间', duration: 3000 });
      return;
    }
    const password: string = this.fPassword.trim();
    if (modeNeedsPassword(mode) && password.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '该模式需要填写连接密钥', duration: 3000 });
      return;
    }
    const target: string = this.fTarget.trim();
    if (modeNeedsTarget(mode) && target.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请填写目标地址', duration: 3000 });
      return;
    }
    const t: NpsWebTunnel | null = this.tunnel;
    const data: NpsTunnelEditData = new NpsTunnelEditData();
    data.mode = mode;
    data.remark = this.fRemark.trim();
    data.port = modeNeedsPort(mode) ? portNum : 0;
    data.target = modeNeedsTarget(mode) ? target : (t !== null ? t.target : '');
    data.password = password;
    data.clientId = clientId;
    data.serverIp = t !== null ? t.serverIp : '';
    data.localPath = t !== null ? t.localPath : '';
    data.stripPre = t !== null ? t.stripPre : '';
    this.saving = true;
    try {
      if (this.isAdd) {
        const msg: string = await api.addTunnel(data);
        this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
        router.back();
      } else {
        const msg: string = await api.editTunnel(this.tunnelId, data);
        this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
        await this.load();
      }
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    this.saving = false;
  }

  async toggleRun(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    const t: NpsWebTunnel | null = this.tunnel;
    if (api === null || t === null || this.saving) {
      return;
    }
    this.saving = true;
    try {
      const msg: string = t.status ? await api.stopTunnel(this.tunnelId) : await api.startTunnel(this.tunnelId);
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1500 });
      await this.load();
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    this.saving = false;
  }

  confirmDelete(): void {
    const t: NpsWebTunnel | null = this.tunnel;
    if (t === null) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '删除隧道',
      message: `将删除隧道 #${t.id}（${t.displayName()}），确定吗？`,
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
      const msg: string = await api.deleteTunnel(this.tunnelId);
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
      router.back();
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    this.saving = false;
  }

  openClient(): void {
    const c: NpsWebClient | null = this.clientInfo;
    if (c === null) {
      return;
    }
    const params: ClientDetailParams = { id: c.id, add: false };
    router.pushUrl({ url: 'pages/ClientDetail', params: params });
  }

  modeOptions(): SelectOption[] {
    const opts: SelectOption[] = [];
    for (const opt of MODE_OPTIONS) {
      opts.push({ value: opt.label });
    }
    return opts;
  }

  clientOptions(): SelectOption[] {
    const opts: SelectOption[] = [];
    for (const c of this.clients) {
      opts.push({ value: `#${c.id} ${c.displayName()}` });
    }
    return opts;
  }

  modeSelectText(): string {
    if (this.modeIndex >= 0 && this.modeIndex < MODE_OPTIONS.length) {
      return MODE_OPTIONS[this.modeIndex].label;
    }
    return 'TCP 隧道';
  }

  modeHintText(): string {
    const mode: string = this.currentMode();
    const idx: number = MODE_OPTIONS.findIndex((opt: TunnelModeOption): boolean => opt.mode === mode);
    return idx >= 0 ? MODE_OPTIONS[idx].hint : '';
  }

  statusText(): string {
    const t: NpsWebTunnel | null = this.tunnel;
    if (t === null) {
      return '--';
    }
    if (t.runStatus) {
      return '运行中';
    }
    return t.status ? '已启用' : '已停用';
  }

  statusColor(): string {
    const t: NpsWebTunnel | null = this.tunnel;
    if (t === null) {
      return '#78909C';
    }
    if (t.runStatus) {
      return '#A5D6A7';
    }
    return t.status ? '#FFCC80' : '#78909C';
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
        Text(this.isAdd ? '新增隧道' : `隧道 #${this.tunnelId}`)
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
                Text('隧道类型')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                Select(this.modeOptions())
                  .selected(this.modeIndex)
                  .value(this.modeSelectText())
                  .height(44)
                  .font({ size: 15 })
                  .fontColor('#ECEFF1')
                  .backgroundColor('#151B21')
                  .borderRadius(8)
                  .optionFontColor('#ECEFF1')
                  .optionBgColor('#1E262E')
                  .selectedOptionFontColor('#FFFFFF')
                  .selectedOptionBgColor('#1565C0')
                  .onSelect((index: number, value: string) => {
                    if (index >= 0 && index < MODE_OPTIONS.length) {
                      this.modeIndex = index;
                    }
                  })
                Text(this.modeHintText())
                  .fontSize(12)
                  .fontColor('#546E7A')
                  .width('100%')
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('所属客户端')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                if (this.clients.length === 0) {
                  Text('服务端暂无客户端，请先创建客户端')
                    .fontSize(13)
                    .fontColor('#FFB74D')
                    .width('100%')
                    .padding({ top: 8, bottom: 8 })
                } else {
                  Select(this.clientOptions())
                    .selected(this.clientIndex)
                    .value(this.clientIndex >= 0 && this.clientIndex < this.clients.length
                      ? `#${this.clients[this.clientIndex].id} ${this.clients[this.clientIndex].displayName()}`
                      : '请选择客户端')
                    .height(44)
                    .font({ size: 15 })
                    .fontColor('#ECEFF1')
                    .backgroundColor('#151B21')
                    .borderRadius(8)
                    .optionFontColor('#ECEFF1')
                    .optionBgColor('#1E262E')
                    .selectedOptionFontColor('#FFFFFF')
                    .selectedOptionBgColor('#1565C0')
                    .onSelect((index: number, value: string) => {
                      if (index >= 0 && index < this.clients.length) {
                        this.clientIndex = index;
                      }
                    })
                }
              }
              .width('100%')

              if (modeNeedsPort(this.currentMode())) {
                Column({ space: 6 }) {
                  Text('服务端端口')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fPort, placeholder: '服务端监听端口 1~65535' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .type(InputType.Number)
                    .onChange((value: string) => {
                      this.fPort = value;
                    })
                }
                .width('100%')
              }

              if (modeNeedsTarget(this.currentMode())) {
                Column({ space: 6 }) {
                  Text('目标地址')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fTarget, placeholder: '例如 127.0.0.1:8080' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .onChange((value: string) => {
                      this.fTarget = value;
                    })
                }
                .width('100%')
              }

              if (modeNeedsPassword(this.currentMode())) {
                Column({ space: 6 }) {
                  Text('连接密钥')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .width('100%')
                  TextInput({ text: this.fPassword, placeholder: '访客需使用相同密钥连接' })
                    .height(44)
                    .fontSize(15)
                    .fontColor('#ECEFF1')
                    .placeholderColor('#546E7A')
                    .backgroundColor('#151B21')
                    .onChange((value: string) => {
                      this.fPassword = value;
                    })
                }
                .width('100%')
              }

              Column({ space: 6 }) {
                Text('备注')
                  .fontSize(13)
                  .fontColor('#90A4AE')
                  .width('100%')
                TextInput({ text: this.fRemark, placeholder: '隧道备注' })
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
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('#1E262E')

            if (!this.isAdd && this.tunnel !== null) {
              Column({ space: 10 }) {
                Row() {
                  Text('状态')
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
                  Text('服务端端口')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(this.tunnel.isP2pLike() ? '不占用端口' : `:${this.tunnel.port}`)
                    .fontSize(13)
                    .fontColor('#ECEFF1')
                }
                .width('100%')

                Row() {
                  Text('入口流量')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(npsFormatBytes(this.tunnel.inletFlow))
                    .fontSize(13)
                    .fontColor('#ECEFF1')
                }
                .width('100%')

                Row() {
                  Text('出口流量')
                    .fontSize(13)
                    .fontColor('#90A4AE')
                    .layoutWeight(1)
                  Text(npsFormatBytes(this.tunnel.exportFlow))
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

            if (!this.isAdd && this.clientInfo !== null) {
              Column({ space: 10 }) {
                Row() {
                  Text('所属客户端')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#ECEFF1')
                    .layoutWeight(1)
                  Text('查看客户端')
                    .fontSize(13)
                    .fontColor('#90CAF9')
                    .onClick(() => {
                      this.openClient();
                    })
                }
                .width('100%')

                Row({ space: 8 }) {
                  Text(`#${this.clientInfo.id}`)
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#90CAF9')
                  Text(this.clientInfo.displayName())
                    .fontSize(14)
                    .fontColor('#ECEFF1')
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(!this.clientInfo.status ? '已禁用' : (this.clientInfo.isConnect ? '在线' : '离线'))
                    .fontSize(12)
                    .fontColor(!this.clientInfo.status ? '#FFB74D'
                      : (this.clientInfo.isConnect ? '#A5D6A7' : '#78909C'))
                }
                .width('100%')

                Text(`密钥  ${this.clientInfo.verifyKey}`)
                  .fontSize(12)
                  .fontColor('#90A4AE')
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding(16)
              .borderRadius(12)
              .backgroundColor('#1E262E')
            }

            Button(this.isAdd ? '创建隧道' : '保存修改')
              .width('100%')
              .height(48)
              .fontSize(17)
              .fontColor('#FFFFFF')
              .backgroundColor('#1565C0')
              .onClick(() => {
                this.save();
              })

            if (!this.isAdd && this.tunnel !== null) {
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
                    Button(this.tunnel.status ? '停止隧道' : '启动隧道')
                      .layoutWeight(1)
                      .height(44)
                      .fontSize(15)
                      .fontColor('#ECEFF1')
                      .backgroundColor('#37474F')
                      .onClick(() => {
                        this.toggleRun();
                      })
                    Button('删除隧道')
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
