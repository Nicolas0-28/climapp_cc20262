import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class ImageCacheService {
  static final CacheManager _cacheManager = DefaultCacheManager();

  static Future<File> getSvgImage(String url) async {
    return await _cacheManager.getSingleFile(url);
  }
}
