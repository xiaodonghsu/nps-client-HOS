# nps-client-HOS

鸿蒙原生（ArkTS）的内网穿透客户端，对接 [ehang-io/nps](https://github.com/ehang-io/nps) 服务端（v0.26.x）。

在 HarmonyOS 手机/平板上运行，通过 nps 服务端桥接端口建立隧道，将服务端指定端口的流量转发到设备可达的内网服务，实现内网穿透。

```
┌────────────┐  TCP 8024   ┌────────────┐   TCP 9001    ┌────────────┐
│  HarmonyOS │ ──────────▶ │ nps 服务端  │ ◀──────────── │  公网访客   │
│  本客户端  │  nps-mux    │ (v0.26.x)  │   curl/浏览器  │            │
└────────────┘ ◀────────── └────────────┘ ────────────▶ └────────────┘
                隧道流量        拨号内网目标                  访问内网服务
               (main + chan)   (tcp/http)
```

## 功能特性

- **nps 桥接协议**：完整实现 v0.26 桥接握手（版本协商、MD5 校验、vkey 认证、main/chan 双连接），对照服务端源码逐字节核对
- **nps-mux 多路复用**：单条 TCP 连接承载多条隧道流，含窗口流控（收发双向）、分片（≤4085 字节）、ping/pong 保活（5s 周期、60 次丢失判死）
- **隧道类型**：`tcp` 直连转发、`http` 隧道（本质为 tcp 转发 + Host 路由在服务端完成）
- **自动重连**：连接断开后 5 秒自动重连，网络切换/服务端重启自愈
- **后台传输**：申请 `DATA_TRANSFER` 长时任务，息屏不中断传输
- **原生 UI**：状态卡片（连接状态、流量统计、活动隧道、重连次数）、实时运行日志控制台、服务器配置页

## MVP 范围与限制

当前版本聚焦 TCP 隧道，以下特性**暂不支持**（收到对应流会记录日志并关闭）：

- 服务端任务开启 `crypt`（加密）或 `compress`（压缩）的隧道 —— 请在 nps Web 端关闭
- KCP / WebSocket 桥接、UDP 隧道、P2P 打洞、文件服务
- 多服务器配置档案（当前为单服务器单档案）

## 环境要求

| 项目 | 要求 |
| --- | --- |
| DevEco Studio | 6.0+ |
| HarmonyOS SDK | compatible 6.1.1(24)，target 26.0.0 |
| 真机运行 | 需配置应用签名（调试签名即可） |
| nps 服务端 | v0.26.x，TCP 桥接端口默认 `8024` |

## 快速开始

### 1. nps 服务端准备

1. 在 nps Web 端【客户端】页新建客户端，复制 `vkey`（压缩/加密保持关闭）
2. 在【隧道】页新建 **tcp** 隧道：
   - 服务端端口：如 `9001`
   - 目标：**手机能访问到的地址**，如 `192.168.1.100:8080`（目标由客户端拨号，不是 nps 所在机器）

### 2. 构建与运行

```bash
git clone https://github.com/xiaodonghsu/nps-client-HOS.git
cd nps-client-HOS
```

**方式 A：DevEco Studio**

用 DevEco Studio 打开工程，File → Project Structure → Signing Configs 勾选 Automatically generate signature，连接设备后点 Run。

**方式 B：命令行（devecocli）**

```bash
# 生成调试签名（首次）
devecocli signature generate --type debug

# 构建
devecocli build

# 安装并启动到已连接设备
devecocli run --device <设备名或序列号>
```

### 3. App 配置

**前置条件: 已部署私有的 NPS 服务端（服务端端口可能是8024），已添加客户端（已有唯一验证密钥vKey），移动端可访问**

1. 打开 App，点右上角【设置】
2. 填写服务器地址（IP/域名）、桥接端口（默认 `8024`）、vKey，保存
3. 回主页点【启动】，状态变为「已连接」即成功

### 4. 验证

**前置条件: 服务端可以看到客户端在线，已为客户端添加TCP隧道，例如40001，映射到一个具体的服务，例如http**

```bash
# 在任意公网机器上访问服务端端口，应返回内网目标服务的内容
curl http://<nps服务器IP>:40001
```

## 项目结构

```
entry/src/main/ets/
├── npc/                        # 核心协议与业务实现（纯 ArkTS，无 UI 依赖）
│   ├── ByteStream.ets          # 字节流组装器（TCP 分片 → 按需精确读取）
│   ├── TcpConn.ets             # TCPSocket 封装：串行发送、waitData/waitAvailable、统一关闭
│   ├── Md5Util.ets             # cryptoFramework MD5 → 小写 hex
│   ├── BridgeClient.ets        # nps 桥接握手（TST/版本/MD5/vkey/main/chan）
│   ├── MuxProtocol.ets         # nps-mux 帧常量与编解码
│   ├── MuxStream.ets           # 单条 mux 流：收发窗口流控（对照 nps-mux conn.go）
│   ├── NpsMuxSession.ets       # mux 会话：帧读循环、9 种 flag 分发、ping 保活
│   ├── LinkInfo.ets            # 新连接 Link JSON 的类型化解析
│   ├── NpcConfig.ets           # 配置模型 + preferences 持久化
│   ├── NpsClient.ets           # 编排器：双连接、重连循环、tcp/http 双向泵、统计
│   └── NpcService.ets          # 单例服务：启停、日志环形缓冲、后台长任务
├── pages/
│   ├── Index.ets               # 主页：状态卡片 + 启停 + 日志控制台
│   └── Settings.ets            # 服务器/vkey 配置页
```

## 协议实现要点

### 桥接握手（全部小端）

```
客户端                                服务端 (bridge_port: 8024)
  │ ── "TST" ──────────────────────▶ │
  │ ── [u32 len]"0.26.0" ──────────▶ │  协议版本（服务端强校验）
  │ ── [u32 len]"0.26.10" ─────────▶ │  客户端版本
  │ ◀────────────── 32B md5("0.26.0")│  版本回校验
  │ ── 32B md5(vkey) ─────────────▶ │  认证
  │ ◀──────────────────── "sucs" ── │  结果（"vkey"=失败）
  │ ── "main" / "chan" ───────────▶ │  用途
```

`main` 连接仅承载信令（p2p 通知、顶替下线）；`chan` 连接承载 nps-mux 会话与隧道流量。

### mux 帧格式（`[u8 flag][i32 id] + payload`）

| flag | 含义 | 附加载荷 |
| --- | --- | --- |
| 0 | PING | `[u16 len][content]`，id=-1 |
| 1 / 8 | PING_RETURN / NEW_CONN_OK | 无（5 字节帧） |
| 2 / 6 / 7 | NEW_CONN_FAIL / NEW_CONN / CONN_CLOSE | 无（5 字节帧） |
| 3 / 4 | NEW_MSG / NEW_MSG_PART | `[u16 len][content ≤ 4085B]` |
| 5 | MSG_SEND_OK（窗口确认） | `[u32 read][u32 窗口高32位]` |

窗口初始 122550 字节，u64 窗口值按低 32 位（已读字节）+ 高 32 位（wait 位 + maxSize）拆分处理，不使用 BigInt。接收端在窗口耗尽时挂起确认、消费后按「等待中/半窗/空窗」条件补发 `MSG_SEND_OK`，发送端阻塞等待确认——与 Go 版 `nps-mux` 行为逐条件对齐，保证大文件传输不因流控死锁。

### 新连接流程

收到 `NEW_CONN` → 建流并回 `NEW_CONN_OK` → 流上先读 `[u32 len][Link JSON]` → 解析 `ConnType/Host/Crypt/Compress` → 拨号 `Host` 并双向泵数据（各自独立背压：TCP 写队列 + mux 发送窗口）。

## 息屏与后台说明

启动客户端时自动申请 `DATA_TRANSFER` 长时任务，正常情况下息屏后传输不中断。以下情况会导致中断：

- 后台长任务申请失败（日志中会有警告）
- 手动划掉应用 / 设备重启
- 超级省电模式强制停止后台

## 验证清单

- [x] `devecocli build` 编译通过（ArkTS 严格模式 15 文件无告警）
- [x] 真机（HUAWEI Mate X5）安装启动冒烟通过
- [ ] tcp 隧道 curl 小请求
- [ ] >1MB 大文件传输（验证窗口流控）
- [ ] 息屏传输不中断
- [ ] 断网 5s 自动重连
- [ ] 6 分钟以上保活（ping/pong）

## Roadmap

- [ ] socks5 隧道支持
- [ ] crypt / compress（配合服务端任务选项）
- [ ] 多服务器配置档案
- [ ] KCP / WebSocket 桥接
- [ ] 麦克风/通知栏快捷控制

## 参考

- [ehang-io/nps](https://github.com/ehang-io/nps) — 服务端与原版客户端（协议对照来源）
- [ehang-io/nps-mux](https://github.com/ehang-io/nps-mux) — 多路复用库（流控逻辑对照来源）
