/// 专辑介绍文案（来源：霉霉专辑介绍文档）
/// 键为 album id，值包含一段介绍与必听曲目。
class AlbumIntro {
  final String intro;
  final List<String> mustListen;

  const AlbumIntro({required this.intro, required this.mustListen});
}

class AlbumIntros {
  AlbumIntros._();

  static const Map<String, AlbumIntro> data = {
    'taylor-swift-2006': AlbumIntro(
      intro:
          '这是霉霉 16 岁时的出道专辑，充满了纯正的乡村风格和少女的青涩感。专辑里的歌曲大多是她自己创作的，讲述着青春期关于暗恋、心碎和成长的故事。',
      mustListen: ['Tim McGraw', 'Teardrops on My Guitar', 'Our Song'],
    ),
    'fearless-2008': AlbumIntro(
      intro:
          '这张专辑是她的成名作，让她一举拿下格莱美年度专辑奖，成为当时最年轻的获奖者。专辑充满了关于初恋、勇气和梦想的童话色彩，是很多人的入坑曲。',
      mustListen: ['Love Story', 'You Belong With Me', 'Fearless'],
    ),
    'fearless-tv-2021': AlbumIntro(
      intro:
          '这是重录计划的开篇之作，也是她的成名格莱美神专。发行不到 24 小时全球销量就突破了 50 万张。专辑收录了原版歌曲，还额外增加了 6 首从未发行过的「From The Vault」珍藏曲目。',
      mustListen: ['Love Story (Taylor’s Version)', 'Fifteen', 'You Belong With Me'],
    ),
    'speak-now-2010': AlbumIntro(
      intro:
          '这张专辑的特别之处在于，所有歌曲都由霉霉独立包揽词曲创作，是她音乐才华的一次集中爆发。专辑主题围绕着少女的倔强、心碎和幻想，情绪非常浓烈。',
      mustListen: ['Mean', 'Dear John', 'Enchanted'],
    ),
    'speak-now-tv-2023': AlbumIntro(
      intro:
          '这是霉霉唯一一张完全由自己包办词曲创作的专辑，重录版在《Red》大获成功后发行。同样收录了多首「珍藏曲目」，让粉丝能听到更多当年被搁置的宝藏歌曲。',
      mustListen: ['Enchanted (Taylor’s Version)', 'Mean', 'I Can See You'],
    ),
    'red-2012': AlbumIntro(
      intro:
          '这是她从乡村转向流行的关键过渡专辑，风格非常多元，融合了乡村、流行、摇滚等多种元素。专辑色彩丰富，既有《All Too Well》这样细腻深刻的叙事神作，也有《22》《We Are Never Ever Getting Back Together》这样的流行爆款。',
      mustListen: ['All Too Well', 'Red', 'I Knew You Were Trouble'],
    ),
    'red-tv-2021': AlbumIntro(
      intro:
          '这是乡村转流行的里程碑之作，发行后立刻引爆全网。最出圈的是《All Too Well》的 10 分钟版本，被许多粉丝奉为「封神」之作。专辑共收录 31 首歌曲，除了重录版，还包含 5 首 B 面歌曲和 10 首珍藏曲目。',
      mustListen: ['All Too Well (10 Minute Version)', 'Red', 'I Bet You Think About Me'],
    ),
    '1989-2014': AlbumIntro(
      intro:
          '这张专辑标志着霉霉彻底转型为流行天后，也是她音乐生涯的里程碑之作。整张专辑充满 80 年代复古的合成器流行（Synth-Pop）风格，旋律抓耳，充满都市的繁华感。',
      mustListen: ['Shake It Off', 'Blank Space', 'Style'],
    ),
    '1989-tv-2023': AlbumIntro(
      intro:
          '这是她从乡村转型流行天后的标志性专辑，也是全球国民度最高的一张。重录版发行首周销量达到 165 万张，创下她个人最好成绩，甚至超过了新专辑。专辑另外收录了 5 首珍藏曲目，让这张经典更加完整。',
      mustListen: ['Style (Taylor’s Version)', 'Blank Space', 'Is It Over Now?'],
    ),
    'reputation-2017': AlbumIntro(
      intro:
          '在经历舆论风波后，这张暗黑风格的专辑是她强势回归的反击之作。专辑以「蛇」为意象，展现了她在风口浪尖下细腻、脆弱又坚定的情感，曲风偏向电子流行与陷阱音乐。',
      mustListen: ['Look What You Made Me Do', 'Delicate', 'End Game'],
    ),
    'lover-2019': AlbumIntro(
      intro:
          '这张专辑的风格变得温柔而多彩，像一道彩虹。它记录了霉霉对爱与自由的思考，旋律抓耳、氛围治愈，展现了她恋爱中甜蜜又浪漫的一面。',
      mustListen: ['Lover', 'Cruel Summer', 'Daylight'],
    ),
    'folklore-2020': AlbumIntro(
      intro:
          '疫情期间，霉霉惊喜发布这张民谣专辑，风格大换血，充满文艺和叙事感。专辑氛围安静又高级，每一首歌都像一首诗篇，也为她赢下格莱美年度专辑。',
      mustListen: ['cardigan', 'exile', 'august'],
    ),
    'evermore-2020': AlbumIntro(
      intro:
          '作为《folklore》的姊妹篇，这张专辑延续民谣风格，但充满冬日氛围和更深刻的故事感。它同样是一张需要细品的专辑，越听越有味道。',
      mustListen: ['willow', 'champagne problems', 'tolerate it'],
    ),
    'midnights-2022': AlbumIntro(
      intro:
          '这张专辑回归流行曲风，以电子合成器为基底，描绘深夜里的心事和自我剖析。整体氛围慵懒又抓耳，诞生了多首热门单曲。',
      mustListen: ['Anti-Hero', 'Karma', 'Lavender Haze'],
    ),
    'ttpd-2024': AlbumIntro(
      intro:
          '被许多粉丝称为「心碎诗人」的集大成之作。专辑文学性极强，文字、旋律和情绪都达到新的高度，是她最成熟、最锋利的一张作品。',
      mustListen: ['Fortnight', 'Down Bad'],
    ),
    'showgirl-2025': AlbumIntro(
      intro:
          '2025 年发行的第十二张录音室专辑，创作于 2024 年欧洲巡演期间。它摆脱了前作的阴郁风格，转向更活力多彩、生机蓬勃的视角，探索内心世界与幕后生活。',
      mustListen: [
        'The Fate of Ophelia',
        'Actually Romantic',
        'The Life of a Showgirl',
      ],
    ),
  };

  static AlbumIntro? of(String albumId) => data[albumId];
}
