import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:photo_manager/photo_manager.dart';

const _permissionOptions = PermissionRequestOption();

FilterOptionGroup _newestFirst() => FilterOptionGroup(
  orders: const [OrderOption(type: OrderOptionType.createDate, asc: false)],
);

String formatChatMediaTime(int seconds) {
  final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$remainder';
}

class ChatMediaGallery extends StatefulWidget {
  const ChatMediaGallery({super.key});

  static Future<List<AssetEntity>> loadRecents({required int count}) async {
    try {
      final permission = await PhotoManager.getPermissionState(
        requestOption: _permissionOptions,
      );
      if (permission.hasAccess) {
        return await PhotoManager.getAssetListPaged(
          page: 0,
          pageCount: count,
          filterOption: _newestFirst(),
        );
      }
    } on Exception {
      // The gallery remains available if the preview strip cannot load.
    }
    return const [];
  }

  @override
  State<ChatMediaGallery> createState() => _ChatMediaGalleryState();
}

class _ChatMediaGalleryState extends State<ChatMediaGallery>
    with WidgetsBindingObserver {
  late Future<List<AssetPathEntity>?> _albums;
  AssetPathEntity? _selectedAlbum;
  bool _awaitingSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _albums = _loadAlbums(requestAccess: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingSettings) {
      _awaitingSettings = false;
      _reloadAlbums();
    }
  }

  Future<List<AssetPathEntity>?> _loadAlbums({
    bool requestAccess = false,
  }) async {
    var permission = await PhotoManager.getPermissionState(
      requestOption: _permissionOptions,
    );
    if (!permission.hasAccess && requestAccess && mounted) {
      permission = await PhotoManager.requestPermissionExtend(
        requestOption: _permissionOptions,
      );
    }
    if (!permission.hasAccess) return null;
    final albums = await PhotoManager.getAssetPathList(
      filterOption: _newestFirst(),
    );
    return [
      ...albums.where((album) => album.isAll),
      ...albums.where((album) => !album.isAll),
    ];
  }

  void _reloadAlbums() {
    setState(() {
      _selectedAlbum = null;
      _albums = _loadAlbums();
    });
  }

  Future<void> _openSettings() async {
    _awaitingSettings = true;
    try {
      await PhotoManager.openSetting();
    } on Exception {
      if (mounted) {
        _awaitingSettings = false;
        _reloadAlbums();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AssetPathEntity>?>(
      future: _albums,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final albums = loading ? null : snapshot.data;
        final album = albums == null || albums.isEmpty
            ? null
            : _selectedAlbum ?? albums.first;
        return Scaffold(
          appBar: AppBar(
            leading: const CloseButton(),
            title: album == null || albums == null
                ? Text('chat_gallery_recents'.tr)
                : DropdownButtonHideUnderline(
                    child: DropdownButton<AssetPathEntity>(
                      value: album,
                      isExpanded: true,
                      menuMaxHeight: 360,
                      style: Theme.of(context).textTheme.titleLarge,
                      borderRadius: BorderRadius.circular(16),
                      items: albums.map((album) {
                        return DropdownMenuItem(
                          value: album,
                          child: Text(
                            album.isAll
                                ? 'chat_gallery_recents'.tr
                                : album.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (value) =>
                          setState(() => _selectedAlbum = value),
                    ),
                  ),
          ),
          body: SafeArea(
            top: false,
            child: switch (snapshot) {
              _ when loading => const Center(
                child: CircularProgressIndicator(),
              ),
              _ when snapshot.hasError => _GalleryMessage(
                message: 'something_went_wrong'.tr,
                actionLabel: 'retry'.tr,
                onAction: _reloadAlbums,
              ),
              _ when albums == null => _GalleryMessage(
                message: 'chat_gallery_permission'.tr,
                actionLabel: 'settings'.tr,
                onAction: _openSettings,
              ),
              _ when album == null => _GalleryMessage(
                message: 'chat_gallery_empty'.tr,
              ),
              _ => _AlbumGrid(key: ValueKey(album.id), album: album),
            },
          ),
        );
      },
    );
  }
}

class _AlbumGrid extends StatefulWidget {
  const _AlbumGrid({super.key, required this.album});

  final AssetPathEntity album;

  @override
  State<_AlbumGrid> createState() => _AlbumGridState();
}

class _AlbumGridState extends State<_AlbumGrid> {
  static const _pageSize = 60;
  final _scroll = ScrollController();
  final _assets = <AssetEntity>[];
  int _page = 0;
  int? _assetCount;
  bool _loading = false;
  bool _hasMore = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadNearEnd);
    _loadPage();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _loadNearEnd() {
    if (!_failed && _scroll.hasClients && _scroll.position.extentAfter < 400) {
      _loadPage();
    }
  }

  Future<void> _loadPage() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final count = _assetCount ??= await widget.album.assetCountAsync;
      if (!mounted) return;
      final assets = count == 0
          ? const <AssetEntity>[]
          : await widget.album.getAssetListPaged(page: _page, size: _pageSize);
      if (!mounted) return;
      setState(() {
        _assets.addAll(assets);
        _page++;
        _hasMore = _page * _pageSize < count;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadNearEnd();
      });
    } on Exception {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_assets.isEmpty && (_failed || !_hasMore)) {
      return _GalleryMessage(
        message: (_failed ? 'something_went_wrong' : 'chat_gallery_empty').tr,
        actionLabel: 'retry'.tr,
        onAction: _failed ? _loadPage : null,
      );
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(8),
          sliver: SliverGrid.builder(
            itemCount: _assets.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
            ),
            itemBuilder: (context, index) {
              final asset = _assets[index];
              return ChatMediaThumbnail(
                key: ValueKey(asset.id),
                asset: asset,
                thumbnailSize: 320,
                onTap: () => Navigator.pop(context, asset),
              );
            },
          ),
        ),
        if (_loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        if (_failed)
          SliverToBoxAdapter(
            child: Center(
              child: TextButton(onPressed: _loadPage, child: Text('retry'.tr)),
            ),
          ),
      ],
    );
  }
}

class _GalleryMessage extends StatelessWidget {
  const _GalleryMessage({
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            if (onAction != null)
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      ),
    );
  }
}

class ChatMediaThumbnail extends StatefulWidget {
  const ChatMediaThumbnail({
    super.key,
    required this.asset,
    required this.thumbnailSize,
    required this.onTap,
  });

  final AssetEntity asset;
  final int thumbnailSize;
  final VoidCallback? onTap;

  @override
  State<ChatMediaThumbnail> createState() => _ChatMediaThumbnailState();
}

class _ChatMediaThumbnailState extends State<ChatMediaThumbnail> {
  late final Future<Uint8List?> _image = widget.asset.thumbnailDataWithSize(
    ThumbnailSize.square(widget.thumbnailSize),
  );

  @override
  Widget build(BuildContext context) {
    final video = widget.asset.type == AssetType.video;
    final icon = video ? Icons.videocam_rounded : Icons.image_outlined;
    final duration = formatChatMediaTime(widget.asset.duration);
    return Semantics(
      label: video
          ? '${'chat_camera_video'.tr} $duration'
          : 'chat_camera_photo'.tr,
      button: true,
      child: Material(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder<Uint8List?>(
                future: _image,
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  final placeholder = Icon(
                    icon,
                    color: Colors.white54,
                    size: 22,
                  );
                  if (bytes == null) return placeholder;
                  return Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  );
                },
              ),
              if (video)
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.play_arrow_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          Text(
                            duration,
                            textScaler: TextScaler.noScaling,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
