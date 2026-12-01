import { router } from '@kit.ArkUI';
import { NpcService } from '../npc/NpcService';
import { NpcConfig } from '../npc/NpcConfig';

@Entry
@ComponentV2
struct Settings {
  @Local serverAddr: string = '';
  @Local bridgePort: string = '8024';
  @Local vkey: string = '';
  @Local showVkey: boolean = false;
  @Local webApiUrl: string = '';
  @Local webUsername: string = '';
  @Local webPassword: string = '';
  private service: NpcService = NpcService.getInstance();

  aboutToAppear(): void {
    const cfg: NpcConfig = this.service.getConfig();
    this.serverAddr = cfg.serverAddr;
    this.bridgePort = `${cfg.bridgePort}`;
    this.vkey = cfg.vkey;
    this.webApiUrl = cfg.webApiUrl;
    this.webUsername = cfg.webUsername;
    this.webPassword = cfg.webPassword;
  }

  build() {
    Column() {
      // 顶部导航
      Row() {
        Text('返回')
          .fontSize(16)
          .fontColor('#90CAF9')
          .onClick(() => {
            router.back();
          })
        Blank()
        Text('连接设置')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#ECEFF1')
        Blank()
        Row()
          .width(64)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      Scroll() {
        Column({ space: 16 }) {
          Text('客户端连接')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#ECEFF1')
            .width('100%')

          Column({ space: 6 }) {
            Text('服务器地址')
              .fontSize(13)
              .fontColor('#90A4AE')
              .width('100%')
            TextInput({ text: this.serverAddr, placeholder: '例如 192.168.1.100 或 nps.example.com' })
              .height(48)
              .fontSize(16)
              .fontColor('#ECEFF1')
              .placeholderColor('#546E7A')
              .backgroundColor('#1E262E')
              .onChange((value: string) => {
                this.serverAddr = value;
              })
          }
          .width('100%')

          Column({ space: 6 }) {
            Text('桥接端口')
              .fontSize(13)
              .fontColor('#90A4AE')
              .width('100%')
            TextInput({ text: this.bridgePort, placeholder: '默认 8024' })
              .height(48)
              .fontSize(16)
              .fontColor('#ECEFF1')
              .placeholderColor('#546E7A')
              .backgroundColor('#1E262E')
              .type(InputType.Number)
              .onChange((value: string) => {
                this.bridgePort = value;
              })
          }
          .width('100%')

          Column({ space: 6 }) {
            Text('客户端密钥 (vkey)')
              .fontSize(13)
              .fontColor('#90A4AE')
              .width('100%')
            Row({ space: 8 }) {
              TextInput({ text: this.vkey, placeholder: '在 nps Web 端新建客户端获取' })
                .height(48)
                .fontSize(16)
                .layoutWeight(1)
                .fontColor('#ECEFF1')
                .placeholderColor('#546E7A')
                .backgroundColor('#1E262E')
                .showPasswordIcon(true)
                .type(this.showVkey ? InputType.Normal : InputType.Password)
                .onChange((value: string) => {
                  this.vkey = value;
                })
              Text(this.showVkey ? '隐藏' : '显示')
                .fontSize(14)
                .fontColor('#90CAF9')
                .onClick(() => {
                  this.showVkey = !this.showVkey;
                })
            }
            .width('100%')
          }
          .width('100%')

          Text('提示：当前版本仅支持 TCP 隧道（tcp 模式），服务端任务的压缩与加密选项需关闭。')
            .fontSize(12)
            .fontColor('#546E7A')
            .width('100%')

          Text('服务端管理 (Web API)')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#ECEFF1')
            .width('100%')
            .margin({ top: 8 })

          Column({ space: 6 }) {
            Text('Web API 端点')
              .fontSize(13)
              .fontColor('#90A4AE')
              .width('100%')
            TextInput({ text: this.webApiUrl, placeholder: '例如 http://192.168.1.100:8080' })
              .height(48)
              .fontSize(16)
              .fontColor('#ECEFF1')
              .placeholderColor('#546E7A')
              .backgroundColor('#1E262E')
              .onChange((value: string) => {
                this.webApiUrl = value;
              })
          }
          .width('100%')

          Column({ space: 6 }) {
            Text('管理员用户名')
              .fontSize(13)
              .fontColor('#90A4AE')
              .width('100%')
            TextInput({ text: this.webUsername, placeholder: 'nps.conf 中的 web_username' })
              .height(48)
              .fontSize(16)
              .fontColor('#ECEFF1')
              .placeholderColor('#546E7A')
              .backgroundColor('#1E262E')
              .onChange((value: string) => {
                this.webUsername = value;
              })
          }
          .width('100%')

          Column({ space: 6 }) {
            Text('管理员密码')
              .fontSize(13)
              .fontColor('#90A4AE')
              .width('100%')
            TextInput({ text: this.webPassword, placeholder: 'nps.conf 中的 web_password' })
              .height(48)
              .fontSize(16)
              .fontColor('#ECEFF1')
              .placeholderColor('#546E7A')
              .backgroundColor('#1E262E')
              .showPasswordIcon(true)
              .type(InputType.Password)
              .onChange((value: string) => {
                this.webPassword = value;
              })
          }
          .width('100%')

          Text('填写后可在首页进入“服务端管理”，直接管理 nps 服务端的客户端与隧道。')
            .fontSize(12)
            .fontColor('#546E7A')
            .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)

      Button('保存')
        .width('90%')
        .height(48)
        .fontSize(17)
        .fontColor('#FFFFFF')
        .backgroundColor('#1565C0')
        .margin({ top: 8, bottom: 32 })
        .onClick(() => {
          const port: number = Number.parseInt(this.bridgePort, 10);
          if (Number.isNaN(port)) {
            this.getUIContext().getPromptAction().showToast({ message: '端口必须是数字', duration: 3000 });
            return;
          }
          const cfg: NpcConfig = new NpcConfig();
          cfg.serverAddr = this.serverAddr.trim();
          cfg.bridgePort = port;
          cfg.vkey = this.vkey.trim();
          cfg.webApiUrl = this.webApiUrl.trim();
          cfg.webUsername = this.webUsername.trim();
          cfg.webPassword = this.webPassword;
          const err: string = cfg.validate();
          if (err.length > 0) {
            this.getUIContext().getPromptAction().showToast({ message: err, duration: 3000 });
            return;
          }
          this.service.saveConfig(cfg).then((): void => {
            this.getUIContext().getPromptAction().showToast({ message: '已保存', duration: 2000 });
            router.back();
          });
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0D1117')
  }
}
