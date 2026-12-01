import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { NpcConfig } from './NpcConfig';
import { NpsClient, NpcStats, NpcLogLevel } from './NpsClient';

export const BUNDLE_NAME: string = 'com.uassist.npsclientHOS';
export const ABILITY_NAME: string = 'EntryAbility';

export interface NpcLogLine {
  id: number;
  time: string;
  level: NpcLogLevel;
  text: string;
}

const MAX_LOG_LINES: number = 500;

/**
 * 客户端服务单例：配置管理、启停控制、日志环形缓冲、后台长任务申请。
 * UI 通过 addListener 订阅变更后自行拉取状态。
 */
export class NpcService {
  private static instance: NpcService | null = null;

  static getInstance(): NpcService {
    if (NpcService.instance === null) {
      NpcService.instance = new NpcService();
    }
    return NpcService.instance;
  }

  private context: common.Context | null = null;
  private config: NpcConfig = new NpcConfig();
  private client: NpsClient | null = null;
  private running: boolean = false;
  private bgRunning: boolean = false;
  private logLines: NpcLogLine[] = [];
  private logSeq: number = 0;
  private listeners: Array<() => void> = [];

  private constructor() {
  }

  /** 首次进入页面时调用，加载持久化配置 */
  async init(context: common.Context): Promise<void> {
    if (this.context !== null) {
      return;
    }
    this.context = context;
    this.config = await NpcConfig.load(context);
    this.appendLog('info', '就绪');
  }

  getConfig(): NpcConfig {
    return this.config;
  }

  async saveConfig(cfg: NpcConfig): Promise<void> {
    this.config = cfg;
    if (this.context !== null) {
      await cfg.save(this.context);
    }
    this.appendLog('info', '配置已保存');
  }

  isRunning(): boolean {
    return this.running;
  }

  getStats(): NpcStats {
    if (this.client !== null) {
      return this.client.getStats();
    }
    const stats: NpcStats = {
      rxBytes: 0,
      txBytes: 0,
      activeStreams: 0,
      totalStreams: 0,
      reconnectCount: 0,
      connectedSince: 0
    };
    return stats;
  }

  /** 返回日志尾部副本（最多 tail 行） */
  getLogs(tail: number): NpcLogLine[] {
    if (this.logLines.length <= tail) {
      return this.logLines.slice();
    }
    return this.logLines.slice(this.logLines.length - tail);
  }

  addListener(cb: () => void): void {
    this.listeners.push(cb);
  }

  removeListener(cb: () => void): void {
    const idx: number = this.listeners.indexOf(cb);
    if (idx >= 0) {
      this.listeners.splice(idx, 1);
    }
  }

  /** 启动客户端；返回 '' 表示成功，否则为错误信息 */
  async start(): Promise<string> {
    if (this.running) {
      return '客户端已在运行';
    }
    const err: string = this.config.validate();
    if (err !== '') {
      return err;
    }
    await this.startBackground();
    const client: NpsClient = new NpsClient(this.config, (level: NpcLogLevel, msg: string): void => {
      this.appendLog(level, msg);
    });
    this.client = client;
    this.running = true;
    client.start();
    this.notify();
    return '';
  }

  stop(): void {
    if (this.client !== null) {
      this.client.stop();
      this.client = null;
    }
    this.running = false;
    this.stopBackground();
    this.notify();
  }

  private async startBackground(): Promise<void> {
    if (this.bgRunning || this.context === null) {
      return;
    }
    try {
      const agentInfo: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: BUNDLE_NAME,
            abilityName: ABILITY_NAME
          }
        ],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0
      };
      const agent: WantAgent = await wantAgent.getWantAgent(agentInfo);
      await backgroundTaskManager.startBackgroundRunning(this.context,
        backgroundTaskManager.BackgroundMode.DATA_TRANSFER, agent);
      this.bgRunning = true;
      this.appendLog('info', '后台长任务已开启');
    } catch (e) {
      this.appendLog('warn', '后台长任务申请失败（不影响前台使用）');
    }
  }

  private stopBackground(): void {
    if (!this.bgRunning || this.context === null) {
      return;
    }
    this.bgRunning = false;
    backgroundTaskManager.stopBackgroundRunning(this.context).then((): void => {
    }).catch((): void => {
      // 忽略
    });
  }

  private appendLog(level: NpcLogLevel, text: string): void {
    this.logSeq++;
    const now: Date = new Date();
    const pad: (n: number) => string = (n: number): string => {
      return n < 10 ? `0${n}` : `${n}`;
    };
    const time: string = `${pad(now.getHours())}:${pad(now.getMinutes())}:${pad(now.getSeconds())}`;
    const line: NpcLogLine = {
      id: this.logSeq,
      time: time,
      level: level,
      text: text
    };
    this.logLines.push(line);
    if (this.logLines.length > MAX_LOG_LINES) {
      this.logLines.splice(0, this.logLines.length - MAX_LOG_LINES);
    }
    this.notify();
  }

  private notify(): void {
    for (const cb of this.listeners) {
      cb();
    }
  }
}
