import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { NpcService, NpcLogLine } from '../npc/NpcService';
import { NpcStats } from '../npc/NpsClient';

const LOG_TAIL_LINES: number = 300;

function formatBytes(bytes: number): string {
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

function formatUptime(sinceMs: number): string {
  if (sinceMs <= 0) {
    return '--';
  }
  const totalSec: number = Math.floor((Date.now() - sinceMs) / 1000);
  const min: number = Math.floor(totalSec / 60);
  const sec: number = totalSec % 60;
  const minText: string = min < 10 ? `0${min}` : `${min}`;
  const secText: string = sec < 10 ? `0${sec}` : `${sec}`;
  return `${minText}:${secText}`;
}

function logColor(level: string): string {
  if (level === 'error') {
    return '#FF6B6B';
  }
  if (level === 'warn') {
    return '#FFB74D';
  }
  return '#B0BEC5';
}

@Entry
@ComponentV2
struct Index {
  @Local running: boolean = false;
  @Local connected: boolean = false;
  @Local serverText: string = '';
  @Local uptimeText: string = '--';
  @Local rxText: string = '0 B';
  @Local txText: string = '0 B';
  @Local activeStreams: number = 0;
  @Local reconnectCount: number = 0;
  @Local logs: NpcLogLine[] = [];
  private service: NpcService = NpcService.getInstance();
  private scroller: Scroller = new Scroller();
  private serviceListener: () => void = (): void => {
    this.refresh();
  };
  private statTimerId: number = -1;

  aboutToAppear(): void {
    const ctx: common.Context = getContext(this);
    this.service.init(ctx).then((): void => {
      this.refresh();
    });
    this.service.addListener(this.serviceListener);
    this.statTimerId = setInterval((): void => {
      this.refresh();
    }, 1000);
    this.refresh();
  }

  aboutToDisappear(): void {
    this.service.removeListener(this.serviceListener);
    if (this.statTimerId >= 0) {
      clearInterval(this.statTimerId);
      this.statTimerId = -1;
    }
  }

  refresh(): void {
    this.running = this.service.isRunning();
    const stats: NpcStats = this.service.getStats();
    this.connected = stats.connectedSince > 0;
    this.serverText = `${this.service.getConfig().serverAddr}:${this.service.getConfig().bridgePort}`;
    this.uptimeText = formatUptime(stats.connectedSince);
    this.rxText = formatBytes(stats.rxBytes);
    this.txText = formatBytes(stats.txBytes);
    this.activeStreams = stats.activeStreams;
    this.reconnectCount = stats.reconnectCount;
    this.logs = this.service.getLogs(LOG_TAIL_LINES);
    if (this.logs.length > 0) {
      this.scrollToBottom();
    }
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('NPS 客户端')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#ECEFF1')
        Blank()
        Text('服务端')
          .fontSize(16)
          .fontColor('#90CAF9')
          .margin({ right: 16 })
          .onClick(() => {
            router.pushUrl({ url: 'pages/ServerManage' });
          })
        Text('设置')
          .fontSize(16)
          .fontColor('#90CAF9')
          .onClick(() => {
            router.pushUrl({ url: 'pages/Settings' });
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      // 状态卡片
      Column({ space: 8 }) {
        Row() {
          Column({ space: 2 }) {
            Text('服务端')
              .fontSize(12)
              .fontColor('#90A4AE')
            Text(this.serverText.length > 0 ? this.serverText : '未配置')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#ECEFF1')
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Column({ space: 2 }) {
            Text('状态')
              .fontSize(12)
              .fontColor('#90A4AE')
            Row({ space: 6 }) {
              Text('●')
                .fontSize(12)
                .fontColor(this.connected ? '#66BB6A' : (this.running ? '#FFB74D' : '#78909C'))
              Text(this.connected ? '已连接' : (this.running ? '连接中' : '未运行'))
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.connected ? '#A5D6A7' : (this.running ? '#FFCC80' : '#B0BEC5'))
            }
          }
          .alignItems(HorizontalAlign.End)
        }
        .width('100%')

        Divider()
          .color('#37474F')

        Row() {
          Column({ space: 2 }) {
            Text('接收')
              .fontSize(12)
              .fontColor('#90A4AE')
            Text(this.rxText)
              .fontSize(15)
              .fontColor('#ECEFF1')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 2 }) {
            Text('发送')
              .fontSize(12)
              .fontColor('#90A4AE')
            Text(this.txText)
              .fontSize(15)
              .fontColor('#ECEFF1')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 2 }) {
            Text('活动隧道')
              .fontSize(12)
              .fontColor('#90A4AE')
            Text(`${this.activeStreams}`)
              .fontSize(15)
              .fontColor('#ECEFF1')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 2 }) {
            Text('重连')
              .fontSize(12)
              .fontColor('#90A4AE')
            Text(`${this.reconnectCount}`)
              .fontSize(15)
              .fontColor('#ECEFF1')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        Text(this.connected ? `已连接 ${this.uptimeText}` : ' ')
          .fontSize(12)
          .fontColor('#78909C')
      }
      .width('100%')
      .padding(16)
      .borderRadius(12)
      .backgroundColor('#1E262E')
      .margin({ left: 16, right: 16 })

      // 启动/停止按钮
      Button(this.running ? '停止' : '启动')
        .width('90%')
        .height(48)
        .fontSize(17)
        .fontColor('#FFFFFF')
        .backgroundColor(this.running ? '#C62828' : '#1565C0')
        .margin({ top: 16, bottom: 12 })
        .onClick(() => {
          if (this.running) {
            this.service.stop();
            this.refresh();
          } else {
            this.service.start().then((err: string): void => {
              if (err.length > 0) {
                this.getUIContext().getPromptAction().showToast({ message: err, duration: 3000 });
              }
              this.refresh();
            });
          }
        })

      // 日志控制台
      Column() {
        Text('运行日志')
          .fontSize(13)
          .fontColor('#90A4AE')
          .padding({ left: 12, top: 8, bottom: 4 })
        Scroll(this.scroller) {
          Column() {
            ForEach(this.logs, (line: NpcLogLine) => {
              Text(`${line.time}  ${line.text}`)
                .fontSize(12)
                .fontColor(logColor(line.level))
                .width('100%')
                .padding({ left: 12, right: 12, top: 2, bottom: 2 })
            }, (line: NpcLogLine) => `${line.id}`)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.None)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 16 })
      .borderRadius(12)
      .backgroundColor('#151B21')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0D1117')
    .onAppear(() => {
      this.scrollToBottom();
    })
  }

  scrollToBottom(): void {
    setTimeout((): void => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 100);
  }
}
