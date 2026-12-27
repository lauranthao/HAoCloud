import Foundation

// 接口路径集中在一处，方便拿到官方文档后只改这里。
// 已核实：lyric 路径与公共参数形态（公开接口示例，2023-12-21）。
// 其余路径按同一命名形态整理，未经官方文档原文核实，待凭证实测后修正。
enum APIEndpoints {
    static let baseURL = "https://openapi.music.163.com"

    static let lyric = "/openapi/music/basic/song/lyric/get/v2" // 已核实
    static let searchSong = "/openapi/music/basic/search/song/get/v1"
    static let searchPlaylist = "/openapi/music/basic/search/playlist/get/v1"
    static let searchAlbum = "/openapi/music/basic/search/album/get/v1"
    static let dailyRecommend = "/openapi/music/basic/recommend/daily/song/get/v1"
    static let recommendPlaylist = "/openapi/music/basic/recommend/playlist/get/v1"
    static let playlistSongs = "/openapi/music/basic/playlist/song/get/v1"
    static let albumSongs = "/openapi/music/basic/album/song/get/v1"
    static let myCreatedPlaylists = "/openapi/music/basic/user/playlist/created/get/v1"
    static let myCollectedPlaylists = "/openapi/music/basic/user/playlist/collected/get/v1"
    static let playURL = "/openapi/music/basic/song/play/url/get/v1"
    static let qrCode = "/openapi/music/basic/user/qrcode/get/v1"
    static let qrStatus = "/openapi/music/basic/user/qrcode/status/get/v1"
    static let userInfo = "/openapi/music/basic/user/info/get/v1"
}
