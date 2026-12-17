part of '../app_shell.dart';

Widget _buildPage(PageState p) {
  switch (p.id) {
    case 'feed':
      return const FeedHome();
    case 'channel':
      return const ChannelScreen();
    case 'profile':
      return const ProfileScreen();
    case 'noteDetail':
      return NoteDetail(p.args as String);
    case 'channelDetail':
      return ChannelDetailScreen(p.args as Channel);
    case 'channelProfile':
      return ChannelProfileScreen(p.args as Channel);
    case 'publish':
      return Publish(
        edit: p.args is Note ? p.args as Note : null,
        initialKind: p.args is String ? p.args as String : null,
        initialScope: p.args is PublishScope ? (p.args as PublishScope).value : null,
        initialChannelId: p.args is PublishScope ? (p.args as PublishScope).channelId : null,
      );
    case 'search':
      return const SearchScreen();
    case 'topic':
      return TopicScreen(p.args as String);
    case 'settings':
      return const Settings();
    case 'aiSettings':
      return const AiSettings();
    case 'storageCleanup':
      return const StorageCleanupScreen();
    case 'lanShare':
      return const LanShareScreen();
    case 'lanConnect':
    case 'family':
      return const LanConnectScreen();
    case 'appView':
      return AppView(p.args as dynamic);
    case 'legal':
      return LegalScreen(p.args is String ? p.args as String : 'terms');
    default:
      return const FeedHome();
  }
}
