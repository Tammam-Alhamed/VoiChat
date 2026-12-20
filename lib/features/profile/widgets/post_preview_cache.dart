import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:mime/mime.dart';

final postPreviewCache = CacheManager(
  Config('profilePostPreviews', fileService: _PreviewFileService()),
);

class _PreviewFileService extends HttpFileService {
  static const _headerLength = 32;
  static const _previewTypes = {
    'image/jpeg',
    'image/png',
    'image/gif',
    'image/webp',
  };

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await super.get(url, headers: headers);
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.accepted) {
      return response;
    }

    final reader = StreamIterator(response.content);
    final header = <int>[];
    final prefix = <List<int>>[];
    try {
      while (header.length < _headerLength && await reader.moveNext()) {
        final chunk = reader.current;
        prefix.add(chunk);
        header.addAll(chunk.take(_headerLength - header.length));
      }

      // An image extension or response header can still point to a video.
      final mimeType = lookupMimeType('', headerBytes: header);
      if (!_previewTypes.contains(mimeType)) {
        throw const FormatException('Unsupported post preview');
      }
      return _ImageResponse(response, _forward(prefix, reader));
    } catch (_) {
      await reader.cancel();
      rethrow;
    }
  }

  Stream<List<int>> _forward(
    List<List<int>> prefix,
    StreamIterator<List<int>> reader,
  ) async* {
    try {
      for (final chunk in prefix) {
        yield chunk;
      }
      prefix.clear();
      while (await reader.moveNext()) {
        yield reader.current;
      }
    } finally {
      await reader.cancel();
    }
  }
}

class _ImageResponse implements FileServiceResponse {
  _ImageResponse(this._response, this.content);

  final FileServiceResponse _response;

  @override
  final Stream<List<int>> content;

  @override
  int? get contentLength => _response.contentLength;

  @override
  int get statusCode => _response.statusCode;

  @override
  DateTime get validTill => _response.validTill;

  @override
  String? get eTag => _response.eTag;

  @override
  String get fileExtension => _response.fileExtension;
}
