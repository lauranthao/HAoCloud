import Foundation

// 官方开放平台接口路径集中在一处，服务端报错时只改这里。
// 已核实（官方文档中心）：下面标注「已核实」的路径与 bizContent 字段名。
// 2026-12-27 逐页对文档标题原文核对：匿名登录、二维码、搜索歌单/专辑、歌单歌曲、我的歌单路径此前写错，已改。
// 用户基本信息、刷新 token 两接口确切路径未记录，不在此编造。
enum APIEndpoints {
    static let baseURL = "https://openncm.music.163.com" // 个人应用走 openncm 域名（官方 CLI 同款）

    // 登录
    static let anonymousLogin = "/openapi/music/basic/oauth2/login/anonymous" // 文档原文，biz: clientId=appId
    static let qrCode = "/openapi/music/basic/user/oauth2/qrcodekey/get/v2" // 文档原文，biz: type=2、expiredKey="300"，返回 qrCodeUrl、uniKey
    static let qrStatus = "/openapi/music/basic/oauth2/device/login/qrcode/get" // 已核实，biz: key、clientId

    // 搜索
    static let searchSong = "/openapi/music/basic/search/song/get/v3" // 已核实，biz: keyword、limit、offset
    static let searchPlaylist = "/openapi/music/basic/search/playlist/get/v2" // 已核实，biz: keyword、limit、offset
    static let searchAlbum = "/openapi/music/basic/search/album/get/v2" // 已核实，biz: keyword、limit、offset

    // 推荐
    static let dailyRecommend = "/openapi/music/basic/recommend/songlist/get/v2" // 已核实，biz: limit（必填，最大 40）
    static let recommendPlaylist = "/openapi/music/basic/recommend/playlist/get" // 已核实，biz: limit

    // 歌单与专辑
    static let playlistDetail = "/openapi/music/basic/playlist/detail/get" // 已核实，biz: id
    static let playlistSongs = "/openapi/music/basic/playlist/song/list/get/v2" // 已核实，biz: id、limit、offset
    static let albumDetail = "/openapi/music/basic/album/detail/get" // 已核实，biz: id
    static let albumSongs = "/openapi/music/basic/album/song/list/get" // 文档原文，biz: id、limit、offset
    static let myCreatedPlaylists = "/openapi/music/basic/user/playlist/create/get" // 已核实，biz: limit、offset
    static let myCollectedPlaylists = "/openapi/music/basic/user/playlist/collect/get" // 已核实，biz: limit、offset

    // 播放与歌词
    static let playURL = "/openapi/music/basic/song/url/get" // 文档原文，biz: id、level
    static let lyric = "/openapi/music/basic/song/lyric/get" // 已核实，biz: id
}
