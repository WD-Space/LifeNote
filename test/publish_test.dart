// 发布页冒烟测试：类型只有「生活 / 网站」两种，网站类型也要有「介绍图片 / 视频」入口。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/models.dart';
import 'package:quanzi_flutter/screens/publish.dart';

void main() {
  testWidgets('类型只有生活与网站，网站可上传介绍图片 / 视频', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish()));
    await tester.pumpAndSettle();

    // 小红书式四个分开入口：上传视频 / 上传图文 / 写长文 / 网站
    expect(find.text('上传视频'), findsOneWidget);
    expect(find.text('上传图文'), findsOneWidget);
    expect(find.text('写长文'), findsOneWidget);
    expect(find.text('网站'), findsOneWidget);

    // 默认图文：入口已按小红书分开，媒体区只出现「添加图片」
    expect(find.text('添加图片 / 视频'), findsWidgets);

    // 切到网站类型
    await tester.tap(find.text('网站'));
    await tester.pumpAndSettle();

    expect(find.text('介绍图片 / 视频'), findsOneWidget);
    expect(find.text('按顺序展示，第一张图片（或你指定的封面）会成为封面'),
        findsOneWidget);
    expect(find.textContaining('https:// 你的网站地址'), findsOneWidget);
  });

  testWidgets('从「网站」入口进入时预选网站类型', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish(initialKind: 'app')));
    await tester.pumpAndSettle();

    // 预选成功后应直接出现地址输入与介绍媒体区
    expect(find.textContaining('https:// 你的网站地址'), findsOneWidget);
    expect(find.text('介绍图片 / 视频'), findsOneWidget);
  });

  testWidgets('媒体区默认一行横滑带序号，可切平铺；话题紧贴正文',
      (WidgetTester tester) async {
    appState.init();
    // 用视频项回填（widget test 里不触发 NetworkImage）：
    // 验证横滑 / 序号角标 / 封面入口 / 平铺切换 / 话题同屏。
    final note = Note.fromJson({
      'id': '1',
      'author_id': 'u1',
      'title': '编辑测试',
      'content': '正文内容',
      'kind': 'video',
      'media': ['/a.mp4', '/b.mp4', '/c.mp4'],
      'media_urls': ['https://x.test/a.mp4', 'https://x.test/b.mp4', 'https://x.test/c.mp4'],
    });
    await tester.pumpWidget(MaterialApp(home: Publish(edit: note)));
    await tester.pumpAndSettle();

    // 默认横滑一行 + 序号角标 + 视频封面入口
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('封面'), findsNWidgets(3));

    // 切平铺宫格
    await tester.tap(find.text('平铺'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('横滑'), findsOneWidget);

    // # 话题就在正文下方，点击插入正文
    expect(find.text('#日常生活'), findsOneWidget);
    await tester.ensureVisible(find.text('#日常生活'));
    await tester.tap(find.text('#日常生活'));
    await tester.pumpAndSettle();
    final body = tester.widget<TextField>(
        find.byType(TextField).at(1)); // 0 标题 / 1 正文
    expect(body.controller!.text, contains('#日常生活'));
  });

  testWidgets('视频入口显示独立的设置封面卡片，且单机发布范围入口保留',
      (WidgetTester tester) async {
    appState.init();
    final note = Note.fromJson({
      'id': '1',
      'author_id': 'u1',
      'title': '视频测试',
      'kind': 'video',
      'media': ['/a.mp4'],
      'media_urls': ['https://x.test/a.mp4'],
    });
    await tester.pumpWidget(MaterialApp(home: Publish(edit: note)));
    await tester.pumpAndSettle();

    // 小红书式「设置封面」卡片：默认取第一帧 + 一键生成
    expect(find.text('设置封面'), findsOneWidget);
    expect(find.text('一键生成'), findsOneWidget);
    expect(find.textContaining('默认取第一帧'), findsOneWidget);
  });

  testWidgets('只上传视频但不写标题时明确提示标题必填', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('上传视频'));
    await tester.pumpAndSettle();

    expect(find.text('写个标题吧（必填）'), findsOneWidget);
    await tester.tap(find.text('发布').last); // 最后一个是右上角发布按钮
    await tester.pumpAndSettle();

    expect(find.text('请先填写标题（必填）'), findsWidgets);
    await tester.pump(const Duration(seconds: 3)); // 等 toast 计时器结束
  });

  test('图文视频混排统一按图片在前、视频在后', () {
    final ordered = orderImagesBeforeVideos(
      ['v1', 'i1', 'v2', 'i2'],
      (e) => e.startsWith('v'),
    );
    expect(ordered, ['i1', 'i2', 'v1', 'v2']);
  });

  test('正文中的 #话题 会去重提取为结构化标签', () {
    expect(
      extractHashtags('周末去海边 #旅行 #美食，再记一次 #旅行 #摄影'),
      ['旅行', '美食', '摄影'],
    );
  });
}
