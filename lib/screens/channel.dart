/// 频道页：只展示本机空间的频道目录，进入频道后才展示消息流。
///
/// 借鉴 Telegram 频道帖的信息设计（这是我们要吸收的部分，不是内容）：
/// - 按频道聚合本机内容，展示真实作品数（无数据不编造）
/// - 频道内按日期胶囊分组
/// - 每条动态：媒体拼贴网格在上，紧凑文本块（标题 + 正文 + #话题）在下
/// 数据全部来自本机空间，不依赖网络或账号。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../domain/entities.dart';
import '../local/local_note_store.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/image_lightbox.dart';
import '../widgets/media_collage.dart';
import '../widgets/q_dialog.dart';
import '../widgets/media_library_grid.dart';
import '../widgets/channel_editor.dart';
import '../widgets/space_chip.dart';
import 'publish.dart' show PublishScope;


part 'channel/channel_model.dart';
part 'channel/channel_directory.dart';
part 'channel/channel_detail.dart';
part 'channel/channel_profile.dart';
