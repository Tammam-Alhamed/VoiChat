import 'package:mime/mime.dart';

class PostModel {
  final String id;
  final String userId;
  final String mediaType;
  final String mediaUrl;
  final String? thumbnail;
  final String createdAt;
  final String updatedAt;

  PostModel({
    required this.id,
    required this.userId,
    required this.mediaType,
    required this.mediaUrl,
    this.thumbnail,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isVideo {
    final type = mediaType.trim().toLowerCase();
    if (type == 'video' || type.startsWith('video/')) return true;
    final path = Uri.tryParse(mediaUrl)?.path ?? mediaUrl;
    return lookupMimeType(path)?.startsWith('video/') ?? false;
  }

  factory PostModel.fromJson(
    Map<String, dynamic> json, {
    String fallbackMediaType = '',
  }) {
    final type = json['media_type']?.toString().trim();
    return PostModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      mediaType: type == null || type.isEmpty ? fallbackMediaType : type,
      mediaUrl: json['media_url']?.toString() ?? '',
      thumbnail: json['thumbnail']?.toString(),
      createdAt: json['createdAt']?.toString() ?? '',
      updatedAt: json['updatedAt']?.toString() ?? '',
    );
  }

  static List<PostModel> listFromJson(Object? json) {
    if (json is! List) return [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(PostModel.fromJson)
        .where((post) => post.id.isNotEmpty)
        .toList();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'media_type': mediaType,
    'media_url': mediaUrl,
    'thumbnail': thumbnail,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}
