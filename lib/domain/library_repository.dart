import 'entities.dart';

/// Content source contract. UI code can use local, LAN-hosted, or cloud data
/// without depending on a concrete database or platform bridge.
abstract interface class LibraryRepository {
  Future<List<LibraryPost>> listPosts({String? channelId, String? query});
  Future<LibraryPost?> getPost(String id);
  Future<void> savePost(LibraryPost post);
  Future<void> deletePost(String id);
  Future<List<LibraryChannel>> listChannels();
  Future<void> saveChannel(LibraryChannel channel);
  Future<List<LibraryMedia>> listMedia();
}

/// Factory used by app startup; concrete platform repositories are wired here.
/// The current WKWebView shell starts with a JSON-backed adapter while the
/// SQLite adapter is developed for native Flutter execution.
LibraryRepository? libraryRepository;
