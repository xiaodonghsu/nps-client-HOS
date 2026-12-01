import { router } from '@kit.ArkUI';
import { NpcService } from '../npc/NpcService';
import { NpcConfig } from '../npc/NpcConfig';
import { NpsWebApi, ClientListResult, TunnelListResult } from '../npsweb/NpsWebApi';
import { NpsWebClient, NpsWebTunnel, TUNNEL_MODES } from '../npsweb/NpsWebModels';
import { ClientDetailParams } from './ClientDetail';
import { TunnelDetailParams } from './TunnelDetail';

@Entry
@ComponentV2
struct ServerManage {
  @Local clients: NpsWebClient[] = [];
  @Local tunnels: NpsWebTunnel[] = [];
  @Local clientSearch: string = '';
  @Local tunnelSearch: string = '';
  @Local loading: boolean = false;
  @Local configured: boolean = false;
  @Local loadError: string = '';
  @Local expandedClientId: number = 0;
  @Local expandedTunnelId: number = 0;
  private api: NpsWebApi | null = null;

  onPageShow(): void {
    const cfg: NpcConfig = NpcService.getInstance().getConfig();
    this.api = NpsWebApi.getShared(cfg);
    this.configured = NpsWebApi.isConfigured(cfg);
    if (this.configured) {
      this.loadAll();
    }
  }

  async loadAll(): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null) {
      return;
    }
    this.loading = true;
    this.loadError = '';
    try {
      const clients: ClientListResult = await api.getClientList(this.clientSearch.trim(), 0, 100);
      this.clients = clients.items;
      // 服务端在 type 为空且 client_id 为 0 时会过滤掉所有隧道，需按模式逐类拉取后合并
      const allTunnels: NpsWebTunnel[] = [];
      for (const mode of TUNNEL_MODES) {
        const result: TunnelListResult = await api.getTunnelList(0, mode, this.tunnelSearch.trim(), 0, 100);
        for (const item of result.items) {
          allTunnels.push(item);
        }
      }
      allTunnels.sort((a: NpsWebTunnel, b: NpsWebTunnel): number => a.id - b.id);
      this.tunnels = allTunnels;
    } catch (e) {
      const err: Error = e as Error;
      this.loadError = err.message.length > 0 ? err.message : '加载失败';
    }
    this.loading = false;
  }

  openClient(id: number): void {
    const params: ClientDetailParams = { id: id, add: false };
    router.pushUrl({ url: 'pages/ClientDetail', params: params });
  }

  addClient(): void {
    const params: ClientDetailParams = { id: 0, add: true };
    router.pushUrl({ url: 'pages/ClientDetail', params: params });
  }

  openTunnel(id: number): void {
    const params: TunnelDetailParams = { id: id, add: false, clientId: 0, type: '' };
    router.pushUrl({ url: 'pages/TunnelDetail', params: params });
  }

  addTunnel(): void {
    const params: TunnelDetailParams = { id: 0, add: true, clientId: 0, type: 'tcp' };
    router.pushUrl({ url: 'pages/TunnelDetail', params: params });
  }

  async toggleClient(item: NpsWebClient): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null || this.loading) {
      return;
    }
    this.loading = true;
    try {
      await api.changeClientStatus(item.id, !item.status);
      this.getUIContext().getPromptAction().showToast({ message: '操作成功', duration: 1500 });
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    await this.loadAll();
  }

  async deleteClient(id: number): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null) {
      return;
    }
    try {
      const msg: string = await api.deleteClient(id);
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    await this.loadAll();
  }

  confirmDeleteClient(item: NpsWebClient): void {
    this.getUIContext().showAlertDialog({
      title: '删除客户端',
      message: `将删除客户端 #${item.id}（${item.displayName()}），其下所有隧道也会一并删除，确定吗？`,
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
          this.deleteClient(item.id);
        }
      }
    });
  }

  async toggleTunnel(item: NpsWebTunnel): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null || this.loading) {
      return;
    }
    this.loading = true;
    try {
      if (item.status) {
        await api.stopTunnel(item.id);
      } else {
        await api.startTunnel(item.id);
      }
      this.getUIContext().getPromptAction().showToast({ message: '操作成功', duration: 1500 });
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    await this.loadAll();
  }

  async deleteTunnel(id: number): Promise<void> {
    const api: NpsWebApi | null = this.api;
    if (api === null) {
      return;
    }
    try {
      const msg: string = await api.deleteTunnel(id);
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
    } catch (e) {
      const err: Error = e as Error;
      this.getUIContext().getPromptAction().showToast({ message: err.message, duration: 3000 });
    }
    await this.loadAll();
  }

  confirmDeleteTunnel(item: NpsWebTunnel): void {
    this.getUIContext().showAlertDialog({
      title: '删除隧道',
      message: `将删除隧道 #${item.id}（${item.displayName()}），确定吗？`,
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
          this.deleteTunnel(item.id);
        }
      }
    });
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
        Text('服务端管理')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#ECEFF1')
        Blank()
        Row() {
          if (this.configured) {
            Text('刷新')
              .fontSize(16)
              .fontColor('#90CAF9')
              .onClick(() => {
                this.loadAll();
              })
          }
        }
        .width(64)
        .justifyContent(FlexAlign.End)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      if (!this.configured) {
        Column({ space: 12 }) {
          Text('未配置服务端管理')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#ECEFF1')
          Text('请在设置中填写服务端 Web API 端点与管理员账号，用于管理 nps 的客户端与隧道。')
            .fontSize(13)
            .fontColor('#90A4AE')
            .textAlign(TextAlign.Center)
          Button('去设置')
            .height(40)
            .fontSize(15)
            .fontColor('#FFFFFF')
            .backgroundColor('#1565C0')
            .margin({ top: 4 })
            .onClick(() => {
              router.pushUrl({ url: 'pages/Settings' });
            })
        }
        .width('100%')
        .padding(24)
        .borderRadius(12)
        .backgroundColor('#1E262E')
        .margin({ left: 16, right: 16, top: 16 })
        .alignItems(HorizontalAlign.Center)
      } else {
        Tabs({ barPosition: BarPosition.Start }) {
          TabContent() {
            Column() {
              Row({ space: 8 }) {
                TextInput({ text: this.clientSearch, placeholder: '搜索备注 / 密钥 / ID' })
                  .height(40)
                  .layoutWeight(1)
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#1E262E')
                  .onChange((value: string) => {
                    this.clientSearch = value;
                  })
                  .onSubmit(() => {
                    this.loadAll();
                  })
                Button('搜索')
                  .height(40)
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .backgroundColor('#37474F')
                  .onClick(() => {
                    this.loadAll();
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 8 })

              Row() {
                Text(`共 ${this.clients.length} 个客户端`)
                  .fontSize(12)
                  .fontColor('#78909C')
                  .layoutWeight(1)
                Text('+ 新增客户端')
                  .fontSize(13)
                  .fontColor('#90CAF9')
                  .onClick(() => {
                    this.addClient();
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 6 })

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
                      this.loadAll();
                    })
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .width('100%')
              } else if (this.loading) {
                Column() {
                  LoadingProgress()
                    .width(36)
                    .height(36)
                    .color('#90CAF9')
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .width('100%')
              } else if (this.clients.length === 0) {
                Column() {
                  Text('暂无客户端')
                    .fontSize(14)
                    .fontColor('#546E7A')
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .width('100%')
              } else {
                List({ space: 10 }) {
                  ForEach(this.clients, (item: NpsWebClient) => {
                    ListItem() {
                      Column({ space: 8 }) {
                        Row() {
                          Text(`#${item.id}`)
                            .fontSize(13)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#90CAF9')
                          Text(item.displayName())
                            .fontSize(15)
                            .fontColor('#ECEFF1')
                            .layoutWeight(1)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .margin({ left: 8 })
                          Text(!item.status ? '已禁用' : (item.isConnect ? '在线' : '离线'))
                            .fontSize(12)
                            .fontColor(!item.status ? '#FFB74D' : (item.isConnect ? '#A5D6A7' : '#78909C'))
                        }
                        .width('100%')

                        Text(`密钥  ${item.verifyKey}`)
                          .fontSize(12)
                          .fontColor('#90A4AE')
                          .width('100%')
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })

                        Row() {
                          Text(item.addr.length > 0 ? `地址  ${item.addr}` : '地址  --')
                            .fontSize(12)
                            .fontColor('#78909C')
                            .layoutWeight(1)
                          if (item.version.length > 0) {
                            Text(`v${item.version}`)
                              .fontSize(12)
                              .fontColor('#78909C')
                          }
                        }
                        .width('100%')

                        Divider()
                          .color('#37474F')

                        Row({ space: 8 }) {
                          Button('详情')
                            .height(30)
                            .fontSize(13)
                            .fontColor('#FFFFFF')
                            .backgroundColor('#1565C0')
                            .onClick(() => {
                              this.openClient(item.id);
                            })
                          Blank()
                          Text('···')
                            .fontSize(16)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#90A4AE')
                            .padding({ left: 12, right: 8, top: 2, bottom: 2 })
                            .onClick(() => {
                              this.expandedClientId = this.expandedClientId === item.id ? 0 : item.id;
                            })
                        }
                        .width('100%')

                        if (this.expandedClientId === item.id) {
                          Row({ space: 8 }) {
                            Button(item.status ? '禁用' : '启用')
                              .height(30)
                              .fontSize(13)
                              .fontColor('#ECEFF1')
                              .backgroundColor('#37474F')
                              .onClick(() => {
                                this.toggleClient(item);
                              })
                            Blank()
                            Text('删除')
                              .fontSize(13)
                              .fontColor('#FF6B6B')
                              .padding({ left: 8, right: 4, top: 4, bottom: 4 })
                              .onClick(() => {
                                this.confirmDeleteClient(item);
                              })
                          }
                          .width('100%')
                        }
                      }
                      .padding(12)
                      .borderRadius(12)
                      .backgroundColor('#1E262E')
                    }
                  }, (item: NpsWebClient) => `${item.id}`)
                }
                .layoutWeight(1)
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 16 })
                .scrollBar(BarState.Auto)
                .edgeEffect(EdgeEffect.Spring)
              }
            }
            .width('100%')
            .height('100%')
          }
          .tabBar('客户端')

          TabContent() {
            Column() {
              Row({ space: 8 }) {
                TextInput({ text: this.tunnelSearch, placeholder: '搜索备注 / 端口 / 目标 / ID' })
                  .height(40)
                  .layoutWeight(1)
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .placeholderColor('#546E7A')
                  .backgroundColor('#1E262E')
                  .onChange((value: string) => {
                    this.tunnelSearch = value;
                  })
                  .onSubmit(() => {
                    this.loadAll();
                  })
                Button('搜索')
                  .height(40)
                  .fontSize(14)
                  .fontColor('#ECEFF1')
                  .backgroundColor('#37474F')
                  .onClick(() => {
                    this.loadAll();
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 8 })

              Row() {
                Text(`共 ${this.tunnels.length} 条隧道`)
                  .fontSize(12)
                  .fontColor('#78909C')
                  .layoutWeight(1)
                Text('+ 新增隧道')
                  .fontSize(13)
                  .fontColor('#90CAF9')
                  .onClick(() => {
                    this.addTunnel();
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 6 })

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
                      this.loadAll();
                    })
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .width('100%')
              } else if (this.loading) {
                Column() {
                  LoadingProgress()
                    .width(36)
                    .height(36)
                    .color('#90CAF9')
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .width('100%')
              } else if (this.tunnels.length === 0) {
                Column() {
                  Text('暂无隧道')
                    .fontSize(14)
                    .fontColor('#546E7A')
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .width('100%')
              } else {
                List({ space: 10 }) {
                  ForEach(this.tunnels, (item: NpsWebTunnel) => {
                    ListItem() {
                      Column({ space: 8 }) {
                        Row() {
                          Text(item.mode)
                            .fontSize(11)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#0D1117')
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(4)
                            .backgroundColor('#90CAF9')
                          Text(`#${item.id}`)
                            .fontSize(13)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#90CAF9')
                            .margin({ left: 8 })
                          Text(item.displayName())
                            .fontSize(15)
                            .fontColor('#ECEFF1')
                            .layoutWeight(1)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .margin({ left: 8 })
                          Text(item.runStatus ? '运行中' : (item.status ? '已启用' : '已停用'))
                            .fontSize(12)
                            .fontColor(item.runStatus ? '#A5D6A7' : (item.status ? '#FFCC80' : '#78909C'))
                        }
                        .width('100%')

                        if (item.isP2pLike()) {
                          Text(`密钥  ${item.password}`)
                            .fontSize(12)
                            .fontColor('#90A4AE')
                            .width('100%')
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        } else {
                          Text(`服务端端口  :${item.port}`)
                            .fontSize(12)
                            .fontColor('#90A4AE')
                            .width('100%')
                        }

                        Text(`目标  ${item.target.length > 0 ? item.target : '--'}`)
                          .fontSize(12)
                          .fontColor('#90A4AE')
                          .width('100%')
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })

                        Text(`客户端  #${item.clientId} ${item.clientRemark}`)
                          .fontSize(12)
                          .fontColor('#78909C')
                          .width('100%')
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })

                        Divider()
                          .color('#37474F')

                        Row({ space: 8 }) {
                          Button('详情')
                            .height(30)
                            .fontSize(13)
                            .fontColor('#FFFFFF')
                            .backgroundColor('#1565C0')
                            .onClick(() => {
                              this.openTunnel(item.id);
                            })
                          Blank()
                          Text('···')
                            .fontSize(16)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#90A4AE')
                            .padding({ left: 12, right: 8, top: 2, bottom: 2 })
                            .onClick(() => {
                              this.expandedTunnelId = this.expandedTunnelId === item.id ? 0 : item.id;
                            })
                        }
                        .width('100%')

                        if (this.expandedTunnelId === item.id) {
                          Row({ space: 8 }) {
                            Button(item.status ? '停止' : '启动')
                              .height(30)
                              .fontSize(13)
                              .fontColor('#ECEFF1')
                              .backgroundColor('#37474F')
                              .onClick(() => {
                                this.toggleTunnel(item);
                              })
                            Blank()
                            Text('删除')
                              .fontSize(13)
                              .fontColor('#FF6B6B')
                              .padding({ left: 8, right: 4, top: 4, bottom: 4 })
                              .onClick(() => {
                                this.confirmDeleteTunnel(item);
                              })
                          }
                          .width('100%')
                        }
                      }
                      .padding(12)
                      .borderRadius(12)
                      .backgroundColor('#1E262E')
                    }
                  }, (item: NpsWebTunnel) => `${item.id}`)
                }
                .layoutWeight(1)
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 16 })
                .scrollBar(BarState.Auto)
                .edgeEffect(EdgeEffect.Spring)
              }
            }
            .width('100%')
            .height('100%')
          }
          .tabBar('隧道')
        }
        .barMode(BarMode.Fixed)
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0D1117')
  }
}
