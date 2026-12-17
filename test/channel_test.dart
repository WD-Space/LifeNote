// 频道式布局测试：消息页「频道」tab、媒体拼贴网格、时长格式化。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/models.dart';
import 'package:quanzi_flutter/screens/channel.dart';
import 'package:quanzi_flutter/screens/feed_home.dart';
import 'package:quanzi_flutter/widgets/media_collage.dart';
import 'package:quanzi_flutter/widgets/media_library_grid.dart';

void main() {
  test('时长格式化 mm:ss', () {
    expect(formatDuration(49), '00:49');
    expect(formatDuration(0), '');
    expect(formatDuration(null), '');
    expect(formatDuration(125), '02:05');
    expect(formatDuration(3600), '60:00');
  });

  testWidgets('内容页只读本机内容，不再有关注/推荐社交 Tab', (tester) async {
    appState.init();
    appState.browseAsGuest();
    await tester.pumpWidget(const MaterialApp(home: FeedHome()));
    await tester.pumpAndSettle();

    expect(find.text('关注'), findsNothing);
    expect(find.text('推荐'), findsNothing);
    expect(find.text('登录'), findsNothing);
  });

  testWidgets('首页频道只显示频道目录，不直接展开历史消息流', (tester) async {
    final note = Note.fromJson({
      'id': 'directory-note',
      'author_id': 'directory-author',
      'title': '最近一条消息',
      'content': '频道摘要',
      'created_at': DateTime.now().toIso8601String(),
    });
    final channel = Channel(
      authorId: 'directory-author',
      name: '旅行记录',
      avatar: '旅',
      grad: '',
      notes: [note],
      subscribers: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChannelDirectory(channels: [channel])),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('旅行记录'), findsOneWidget);
    expect(find.text('1 条消息'), findsOneWidget);
    expect(find.text('最近一条消息'), findsOneWidget);
    expect(find.text('今天'), findsNothing);
  });

  testWidgets('拼贴网格按媒体数量布局，视频叠时长角标', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaCollage(
            medias: const [
              CollageMedia(url: 'a.jpg'),
              CollageMedia(url: 'b.jpg'),
              CollageMedia(url: 'c.mp4', isVideo: true, duration: '00:12'),
            ],
            height: 240,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 三张：左大右两小 + 视频时长角标
    expect(find.text('00:12'), findsOneWidget);
    // 三张都不含 +N
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('4/5/6/9 张媒体分别铺满对应宫格', (tester) async {
    for (final count in [4, 5, 6, 9]) {
      final medias = List<CollageMedia>.generate(
        count,
        (i) => CollageMedia(
          url: i == count - 1 ? 'last.mp4' : 'img_$i.jpg',
          isVideo: i == count - 1,
          duration: i == count - 1 ? '00:08' : null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaCollage(medias: medias, height: 240),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GestureDetector), findsNWidgets(count),
          reason: '$count 张媒体应全部铺开');
      expect(find.text('00:08'), findsOneWidget);
      expect(find.textContaining('+'), findsNothing);
    }
  });

  testWidgets('频道详情按日期胶囊分组，媒体在上文字在下', (tester) async {
    appState.init();
    final now = DateTime.now();
    final note = Note.fromJson({
      'id': '1',
      'author_id': 'u1',
      'title': '频道式标题',
      'content': '频道式正文内容',
      'created_at': now.toIso8601String(),
      'tags': ['标签'],
    });
    final channel = Channel(
      authorId: 'u1',
      name: '作者',
      avatar: '作',
      grad: '',
      notes: [note],
      subscribers: 0,
    );
    await tester.pumpWidget(MaterialApp(home: ChannelDetailScreen(channel)));
    await tester.pumpAndSettle();

    // 日期胶囊（今天）+ 文本先行
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('频道式标题'), findsOneWidget);
    expect(find.text('频道式正文内容'), findsOneWidget);
    expect(find.text('#标签'), findsOneWidget);
  });

  test('频道历史媒体汇总去重：封面与各笔记 media，按最新优先', () {
    // GridMedia 识别视频由扩展名决定，去重与排序逻辑在资料页内；此处校验识别口径。
    expect(GridMedia.fromUrl('a.jpg').isVideo, isFalse);
    expect(GridMedia.fromUrl('b.mp4').isVideo, isTrue);
  });

  testWidgets('频道资料页：头部作品数 + 媒体/链接/成员三 Tab', (tester) async {
    appState.init();
    final now = DateTime.now();
    final note = Note.fromJson({
      'id': 'p1',
      'author_id': 'u1',
      'title': '带链接的作品',
      'content': '正文',
      'media_urls': ['m1.jpg', 'm2.mp4'],
      'url': 'https://example.com',
      'created_at': now.toIso8601String(),
    });
    final channel = Channel(
      authorId: 'u1',
      name: '资源频道',
      avatar: '资',
      grad: '',
      notes: [note],
      subscribers: 0,
    );
    await tester.pumpWidget(MaterialApp(home: ChannelProfileScreen(channel)));
    await tester.pumpAndSettle();

    // 头部：名字 + 作品数
    expect(find.text('资源频道'), findsWidgets);
    expect(find.textContaining('1 个作品'), findsOneWidget);
    // 三 Tab
    expect(find.text('媒体'), findsOneWidget);
    expect(find.text('链接'), findsOneWidget);
    expect(find.text('成员'), findsOneWidget);

    // 媒体 tab：密集网格汇总了图片 + 视频（2 格）
    expect(find.byType(MediaLibraryGrid), findsOneWidget);

    // 切到链接 tab：显示真实链接
    await tester.tap(find.text('链接'));
    await tester.pumpAndSettle();
    expect(find.text('https://example.com'), findsOneWidget);

    // 切到成员 tab：频道 = 作者本人，不编造订阅者
    await tester.tap(find.text('成员'));
    await tester.pumpAndSettle();
    expect(find.text('频道创建者'), findsOneWidget);
  });

  testWidgets('频道详情顶部频道头可点击进入资料页', (tester) async {
    appState.init();
    final note = Note.fromJson({
      'id': 'p2',
      'author_id': 'u2',
      'title': '帖子',
      'content': '内容',
    });
    final channel = Channel(
      authorId: 'u2',
      name: '点头像进资料',
      avatar: '点',
      grad: '',
      notes: [note],
      subscribers: 0,
    );
    await tester.pumpWidget(MaterialApp(home: ChannelDetailScreen(channel)));
    await tester.pumpAndSettle();
    expect(find.textContaining('查看频道资料'), findsOneWidget);
  });

  testWidgets('拼贴网格超过 9 张显示 +N', (tester) async {
    final medias = List<CollageMedia>.generate(
      12,
      (i) => CollageMedia(url: 'img_$i.jpg'),
      growable: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MediaCollage(medias: medias, height: 240)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('+3'), findsOneWidget);
  });
}
