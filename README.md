# HAo 云音

接入网易云音乐官方开放平台的 iOS 原生音乐播放器。SwiftUI + AVPlayer，零第三方依赖，最低 iOS 17。

## 凭证（入驻已完成，凭证自己填）

个人开发者入驻已完成、应用已上线。凭证不进代码仓库、不写进 App 包，只能自己填：

1. 打开开放平台控制台应用详情：https://developer.music.163.com/st/developer/controlCenter/appManage
2. 取 AppID 和 PrivateKey（PrivateKey 要完整填写，漏掉尾部会认证失败）。
3. 打开 App，到「设置 → 凭证管理」粘贴填写（每个输入框有粘贴按钮），点「测试连接」。测试走匿名登录，成功说明签名和凭证已被服务端接受。
4. 凭证只存在手机 Keychain 里，不要发给任何人。
5. 填好后到「设置 → 扫码登录」，用网易云音乐 App 扫码。未登录时搜索、推荐歌单、播放、歌词走匿名 token；每日推荐和我的歌单需要实名登录。

开放平台首页：https://developer.music.163.com/st/developer
入驻指南：https://developer.music.163.com/st/developer/document?docId=9504d35aa41a47c6ac9830b2dbf48f94

## 功能

- 首页：推荐歌单、每日推荐（登录后）
- 搜索：歌曲 / 歌单 / 专辑
- 我的歌单：创建与收藏（登录后）
- 歌单、专辑详情与播放全部
- 播放：AVPlayer 后台播放、锁屏与控制中心控制、迷你播放器、全屏播放器、进度拖动、队列、顺序 / 随机 / 单曲循环、歌词同步（点封面切换，点歌词行跳转）
- 设置：凭证管理（填写 / 修改 / 清除 / 测试连接）、登录状态、退出登录、关于

## 已知限制（先说清）

- 个人应用每日调用额度 5000 次/天，超了服务端会限流报错（错误码 -444/-445/-446），App 会如实提示。
- 曲库可见限制：部分歌曲官方返回 `visible=false`，明确不可播，SVIP 也一样。每日推荐里多数可能不可播。App 会标注「不可播」并在播放队列里跳过，不承诺全曲库能听。
- 播放地址拿官方默认档，不虚标音质；无版权或权益限制时官方可能不返回地址，App 如实报错。
- 只播官方接口按账号权益返回的播放地址，不走非官方线路，不绕会员与版权。
- 登录 token 默认 7 天，过期后重新扫码；refreshToken 已存 Keychain 备用。
- 未真机验证：界面、后台播放、锁屏控制、扫码登录都要装到真机确认。

## 接口核实状态

公共参数已核实：`appId`、`sign`、`signType=RSA_SHA256`、`timestamp`（毫秒）、`accessToken`（需用户态时）、`bizContent`（业务 JSON 字符串）、`device`（设备 JSON 字符串）。签名：参数按名 ASCII 字典序、`key=value` 以 `&` 连接、空值不参与、UTF-8 后 RSA_SHA256 PKCS#1 v1.5 私钥签名、Base64 放 `sign`。通用返回 `{code, message, data}`，成功 `code=200`。

已核实接口（路径集中在 `HAoCloud/Services/APIEndpoints.swift`）：

- 匿名登录 `/openapi/music/basic/oauth2/anonymous/login`（biz 空；返回 `data.accessToken{accessToken,refreshToken,expireTime,scopes}`）
- 获取登录二维码 `/openapi/music/basic/oauth2/device/login/qrcode`（biz: `clientId`）
- 轮询二维码状态 `/openapi/music/basic/oauth2/device/login/qrcode/get`（biz: `key`、`clientId`，必须带匿名 token 轮询；status 800 过期 / 801 等待 / 802 授权中 / 803 成功）
- 搜索歌曲 `/openapi/music/basic/search/song/get/v3`、搜索歌单 `/openapi/music/basic/search/playlist/get`、搜索专辑 `/openapi/music/basic/search/album/get`（biz: `keyword`、`limit`、`offset`；歌曲 `id` 即加密 id，`visible` 标记可播）
- 每日推荐 `/openapi/music/basic/recommend/songlist/get/v2`（biz: `limit` 必填、最大 40，需实名 token）
- 推荐歌单 `/openapi/music/basic/recommend/playlist/get`（biz: `limit`）
- 歌单详情 `/openapi/music/basic/playlist/detail/get`、歌单歌曲 `/openapi/music/basic/playlist/song/list/get`（biz: `id`，歌曲另带 `limit`、`offset`）
- 专辑详情 `/openapi/music/basic/album/detail/get`（biz: `id`）
- 我的创建歌单 `/openapi/music/basic/user/playlist/created/get`、收藏歌单 `/openapi/music/basic/user/playlist/collected/get`（biz: `limit`、`offset`，需实名 token）
- 播放地址 `/openapi/music/basic/song/url/get`（biz: `id`；返回 `data{url,level,type,size}`，无权益时 `url` 可为空）
- 歌词 `/openapi/music/basic/song/lyric/get`（biz: `id`；返回 `data{lrc:{lyric},tlyric:{lyric}}`，优先原文）

未核实、待实测：

- 专辑歌曲路径：暂用 `/openapi/music/basic/album/song/list/get` 形态，文档未记录确切路径。
- device 取值：个人应用专属取值文档未写，现填 iOS 合理值（`deviceType=phone`、`os=iOS`、`brand=Apple`、`channel=hao` 等），隔离在 `APIClient` 的 device 段，服务端报错只改那里。
- 播放 `level` 取值：未核实，先不传，拿官方默认档。
- 用户基本信息、刷新 token 两接口确切路径未记录：登录后只显示「已登录」，不假装拿昵称；token 过期提示重新扫码。
- 返回 JSON 结构细节用灵活解析兜底（`APIClient` 解析段），实测后收紧。

## 打包

GitHub Actions 手动触发 `.github/workflows/ios.yml`，在 macOS 上打未签名 IPA，产物名 `HAoCloud-0.1.0-build10.ipa`，与 Info.plist 的 0.1.0 / build 10 一致。未签名 IPA 需要自签后安装。

版本：0.1.0 build 10，bundle id `com.haostudio.haocloud`。
