import Foundation

// 官方开放平台接口路径集中在一处，服务端报错时只改这里。
// 已核实（官方文档中心）：下面标注「已核实」的路径与 bizContent 字段名。
// 未核实：albumSongs 路径，文档未记录确切路径，按同形态整理，待实测。
// 用户基本信息、刷新 token 两接口确切路径未记录，不在此编造。
enum APIEndpoints {
    static let baseURL = "https://openapi.music.163.com"

    // 登录
    static let anonymousLogin = "/openapi/music/basic/oauth2/anonymous/login" // 已核实，biz 空
    static let qrCode = "/openapi/music/basic/oauth2/device/login/qrcode" // 已核实，biz: clientId
    static let qrStatus = "/openapi/music/basic/oauth2/device/login/qrcode/get" // 已核实，biz: key、clientId

    // 搜索
    static let searchSong = "/openapi/music/basic/search/song/get/v3" // 已核实，biz: keyword、limit、offset
    static let searchPlaylist = "/openapi/music/basic/search/playlist/get" // 已核实，biz: keyword、limit、offset
    static let searchAlbum = "/openapi/music/basic/search/album/get" // 已核实，biz: keyword、limit、offset

    // 推荐
    static let dailyRecommend = "/openapi/music/basic/recommend/songlist/get/v2" // 已核实，biz: limit（必填，最大 40）
    static let recommendPlaylist = "/openapi/music/basic/recommend/playlist/get" // 已核实，biz: limit

    // 歌单与专辑
    static let playlistDetail = "/openapi/music/basic/playlist/detail/get" // 已核实，biz: id
    static let playlistSongs = "/openapi/music/basic/playlist/song/list/get" // 已核实，biz: id、limit、offset
    static let albumDetail = "/openapi/music/basic/album/detail/get" // 已核实，biz: id
    static let albumSongs = "/openapi/music/basic/album/song/list/get" // 未核实，biz: id、limit、offset，待实测
    static let myCreatedPlaylists = "/openapi/music/basic/user/playlist/created/get" // 已核实，biz: limit、offset
    static let myCollectedPlaylists = "/openapi/music/basic/user/playlist/collected/get" // 已核实，biz: limit、offset

    // 播放与歌词
    static let playURL = "/openapi/music/basic/song/url/get" // 已核实，biz: id
    static let lyric = "/openapi/music/basic/song/lyric/get" // 已核实，biz: id
}
