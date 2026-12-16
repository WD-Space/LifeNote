/// Platform-independent domain values for the private library.
/// Persistence adapters may map these to SQLite, JSON, or a LAN API.
library;

enum PostKind { imageText, video, thought, article, link, legacyApp }

enum SpaceVisibility { private, lan, public }

class LibraryAttachment {
  final String id;
  final String name;
  final String mimeType;
  final int sizeBytes;
  final String? mediaRef;
  final String? url;

  const LibraryAttachment({
    this.id = '',
    required this.name,
    this.mimeType = 'application/octet-stream',
    this.sizeBytes = 0,
    this.mediaRef,
    this.url,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'ref': mediaRef,
    'url': url,
  };

  factory LibraryAttachment.fromJson(
    Map<String, dynamic> json,
  ) => LibraryAttachment(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    mimeType:
        (json['mimeType'] ?? json['mime_type'] ?? 'application/octet-stream')
            .toString(),
    sizeBytes:
        (json['sizeBytes'] as num? ?? json['size_bytes'] as num?)?.toInt() ?? 0,
    mediaRef: (json['ref'] ?? json['mediaRef'])?.toString(),
    url: json['url']?.toString(),
  );
}

class LibraryPost {
  final String id;
  final PostKind kind;
  final String title;
  final String body;
  final String? url;
  final String? channelId;
  final List<String> mediaIds;
  final List<LibraryAttachment> attachments;
  final List<String> tags;
  final String? legacyId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const LibraryPost({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.url,
    this.channelId,
    this.mediaIds = const [],
    this.attachments = const [],
    this.tags = const [],
    this.legacyId,
  });
}

class LibraryMedia {
  final String id;
  final String ref;
  final String originalName;
  final int sizeBytes;
  final String? mimeType;
  final DateTime? capturedAt;
  final double? latitude;
  final double? longitude;

  const LibraryMedia({
    required this.id,
    required this.ref,
    required this.originalName,
    required this.sizeBytes,
    this.mimeType,
    this.capturedAt,
    this.latitude,
    this.longitude,
  });
}

class LibraryChannel {
  final String id;
  final String name;
  final String description;
  final String? coverMediaId;
  final SpaceVisibility visibility;
  final DateTime createdAt;
  final DateTime updatedAt;

  LibraryChannel({
    required this.id,
    required this.name,
    this.description = '',
    this.coverMediaId,
    this.visibility = SpaceVisibility.private,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt =
           createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
       updatedAt =
           updatedAt ??
           createdAt ??
           DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'coverMediaId': coverMediaId,
    'visibility': visibility.name,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory LibraryChannel.fromJson(Map<String, dynamic> json) => LibraryChannel(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    description: (json['description'] ?? '').toString(),
    coverMediaId: json['coverMediaId']?.toString(),
    visibility: SpaceVisibility.values.firstWhere(
      (v) => v.name == json['visibility'],
      orElse: () => SpaceVisibility.private,
    ),
    createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()),
    updatedAt: DateTime.tryParse((json['updatedAt'] ?? '').toString()),
  );
}

PostKind postKindFromLegacy(String value) => switch (value) {
  'video' => PostKind.video,
  'thought' => PostKind.thought,
  'article' || 'text' => PostKind.article,
  'link' => PostKind.link,
  'app' => PostKind.legacyApp,
  _ => PostKind.imageText,
};
