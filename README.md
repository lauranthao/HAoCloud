# HAo 云音

接入网易云音乐官方开放平台的 iOS 原生音乐播放器。SwiftUI + AVPlayer，零第三方依赖，最低 iOS 17。

## 先拿到凭证

1. 打开网易云音乐开放平台：https://developer.music.163.com/st/developer
2. 个人入驻申请：https://developer.music.163.com/st/developer/apply/account?type=INDIVIDUAL
3. 入驻指南：https://developer.music.163.com/st/developer/document?docId=9504d35aa41a47c6ac9830b2dbf48f94
4. 审核通过后在控制台取 AppID 和 PrivateKey（PrivateKey 要完整填写）。
5. 打开 App，到「设置 → 凭证管理」填写，点「测试连接」。凭证只存在手机 Keychain 里，不进代码仓库。
6. 填好后到「设置 → 扫码登录」，用网易云音乐 App 扫码。

## 功能

- 首页：推荐歌单、每日推荐（登录后）
- 搜索：歌曲 / 歌单 / 专辑
- 我的歌单：创建与收藏（登录后）
- 歌单、专辑详情与播放全部
- 播放：AVPlayer 后台播放、锁屏与控制中心控制、迷你播放器、全屏播放器、进度拖动、队列、顺序 / 随机 / 单曲循环、歌词同步（点封面切换，点歌词行跳转）
- 设置：凭证管理（填写 / 修改 / 清除 / 测试连接）、登录状态、退出登录、关于

## 已知限制（先说清）

- 个人应用有每日调用额度，公开实测约 5000 次/天，超了服务端会报错，App 会如实显示。
- 曲库可见限制：部分歌曲官方返回 `visible=false`，明确不可播，SVIP 也一样。实测每日推荐里多数可能不可播。App 会标注「不可播」并在播放队列里跳过，不承诺全曲库能听。
- 只播官方接口按账号权益返回的播放地址，不走非官方线路，不绕会员与版权。
- 未真机验证：界面、后台播放、锁屏控制、扫码登录都要装到真机确认。

## 接口核实状态

已核实（公开接口示例，2023-12-21）：

- 域名 `openapi.music.163.com`，路径形态 `/openapi/music/basic/...`
- 歌词接口 `GET /openapi/music/basic/song/lyric/get/v2`，`bizContent={"songId":"<加密ID>"}`
- 公共参数：`appId`、`signType=RSA_SHA256`、`timestamp`、`device`（JSON）、`bizContent`（JSON）、`accessToken`、`appSecret`

未核实、待凭证实测：

- 其余接口路径（搜索、每日推荐、推荐歌单、歌单/专辑歌曲、我的歌单、播放地址、二维码生成与轮询、用户信息）按同一命名形态整理，集中在 `HAoCloud/Services/APIEndpoints.swift` 一处，拿到官方文档或实测报错后只改那里。
- 签名拼串规则（参数按 key 升序、`key=value` 以 `&` 连接、排除 `sign`、RSA_SHA256 PKCS#1 v1.5、Base64）集中在 `HAoCloud/Services/Signer.swift`，服务端报签名错误时只改那里。
- 返回 JSON 结构用灵活解析（`APIClient` 的解析段），实测后收紧。
- 匿名 token 接口未核实，App 没有假装接入；未登录时搜索等功能照常尝试，需要登录的功能会明确提示。

## 打包

GitHub Actions 手动触发 `.github/workflows/ios.yml`，在 macOS 上打未签名 IPA，产物名 `HAoCloud-0.1.0-build1.ipa`，与 Info.plist 的 0.1.0 / build 1 一致。未签名 IPA 需要自签后安装。

版本：0.1.0 build 1，bundle id `com.haostudio.haocloud`。
