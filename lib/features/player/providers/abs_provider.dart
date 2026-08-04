import 'package:collection/collection.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shelfsdk/audiobookshelf_api.dart' as shelfsdk;
import 'package:vaani/api/api_provider.dart';
import 'package:vaani/api/library_item_provider.dart';
import 'package:vaani/db/available_boxes.dart';
import 'package:vaani/features/downloads/providers/download_manager.dart';
import 'package:vaani/features/per_book_settings/providers/book_settings_provider.dart';
import 'package:vaani/features/player/core/abs_audio_player.dart';
import 'package:vaani/features/settings/app_settings_provider.dart';
import 'package:vaani/shared/extensions/model_conversions.dart';
import 'package:rxdart/rxdart.dart';
import 'package:vaani/shared/utils/helper.dart';

part 'abs_provider.g.dart';

final _playlistBox = HiveBoxes.playlistBox;

// 播放器激活状态
@riverpod
bool playerActive(Ref ref) {
  return ref.watch(currentBookProvider) != null;
}

@Riverpod(keepAlive: true)
audio.AudioPlayer audioPlayer(Ref ref) {
  final player = audio.AudioPlayer();
  ref.onDispose(player.dispose);
  if (Helper.isWindows()) {
    // final audioService = WindowsAudioService(ref, player);
    // ref.onDispose(audioService.dispose);
  }
  return player;
}

final offset = Duration(milliseconds: 10);

@Riverpod(keepAlive: true)
class AbsPlayer extends _$AbsPlayer {
  @override
  AbsAudioPlayer build() {
    final audioPlayer = ref.watch(audioPlayerProvider);
    Future.microtask(() => init());
    final absPlayer = AbsAudioPlayer(audioPlayer, ref);
    // 取消 positionStream 等内部订阅，避免 keepAlive provider 重建时泄漏。
    ref.onDispose(absPlayer.dispose);
    return absPlayer;
  }

  Future<void> init() async {
    if (_playlistBox.values.isEmpty) {
      return;
    }
    final activeLibraryItemId = _playlistBox.getAt(0);
    if (activeLibraryItemId != null) {
      final libraryItem = await ref.read(
        libraryItemProvider(activeLibraryItemId).selectAsync((v) => v),
      );
      final book = libraryItem.media.asBookExpanded;
      load(book, play: false, force: true);
    }
  }

  Future<void> load(
    shelfsdk.BookExpanded book, {
    Duration? initialPosition,
    bool play = true,
    bool force = false,
  }) async {
    if (!force &&
        (state.book == book ||
            state.book?.libraryItemId == book.libraryItemId)) {
      state.playOrPause();
      return;
    }
    final api = ref.read(authenticatedApiProvider);
    final downloadManager = ref.read(simpleDownloadManagerProvider);
    final libItem = await ref.read(
      libraryItemProvider(book.libraryItemId).future,
    );
    final downloadedUris = await downloadManager.getDownloadedFilesUri(libItem);

    final bookSettings = ref.read(bookSettingsProvider(book.libraryItemId));
    var bookPlayerSettings = bookSettings.playerSettings;
    var appPlayerSettings = ref.read(appSettingsProvider).playerSettings;

    var configurePlayerForEveryBook =
        appPlayerSettings.configurePlayerForEveryBook;

    if (initialPosition == null) {
      final mediaProgress = await ref.read(
        currentTimeProvider(book.libraryItemId).future,
      );
      initialPosition = mediaProgress?.currentTime;
    }

    await state.load(
      book,
      baseUrl: api.baseUrl,
      // authToken 为空时兜底为空串，避免 Null check 崩溃；
      // 空 token 会触发鉴权失败而非硬崩溃。
      token: api.token ?? '',
      initialPosition: initialPosition,
      downloadedUris: downloadedUris,
      start: bookSettings.playerSettings.skipChapterStart,
      end: bookSettings.playerSettings.skipChapterEnd,
      force: force,
    );
    ref.notifyListeners();
    // set the volume
    await state.setVolume(
      configurePlayerForEveryBook
          ? bookPlayerSettings.preferredDefaultVolume ??
                appPlayerSettings.preferredDefaultVolume
          : appPlayerSettings.preferredDefaultVolume,
    );
    // set the speed
    await state.setSpeed(
      configurePlayerForEveryBook
          ? bookPlayerSettings.preferredDefaultSpeed ??
                appPlayerSettings.preferredDefaultSpeed
          : appPlayerSettings.preferredDefaultSpeed,
    );
    if (play) {
      await state.play();
      _playlistBox.clear();
      _playlistBox.add(book.libraryItemId);
    }
  }
}

@riverpod
class PlayerState extends _$PlayerState {
  @override
  audio.PlayerState build() {
    final player = ref.read(audioPlayerProvider);
    player.playerStateStream.listen((playerState) {
      if (playerState != state) {
        state = playerState;
      }
    });
    return player.playerState;
  }

  bool isLoading(String itemId) {
    final book = ref.read(currentBookProvider);
    return book?.libraryItemId == itemId &&
        !state.playing &&
        state.processingState == audio.ProcessingState.loading;
  }

  bool isPlaying() {
    return state.playing;
  }
}

@riverpod
class CurrentTime extends _$CurrentTime {
  @override
  Future<shelfsdk.MediaProgress?> build(String libraryItemId) async {
    final me = await ref.watch(meProvider.future);
    final userProgress = me.mediaProgress?.firstWhereOrNull(
      (element) => element.libraryItemId == libraryItemId,
    );
    return userProgress;
  }
}

@Riverpod(keepAlive: true)
class CurrentBook extends _$CurrentBook {
  @override
  shelfsdk.BookExpanded? build() {
    final absPlayer = ref.watch(absPlayerProvider);
    return absPlayer.book;
  }
}

@riverpod
class CurrentChapter extends _$CurrentChapter {
  @override
  shelfsdk.BookChapter? build() {
    final absPlayer = ref.watch(absPlayerProvider);
    absPlayer.chapterStream.listen((chapter) {
      if (chapter != state) {
        state = chapter;
      }
    });
    return absPlayer.currentChapter;
  }
}

/// 进度条显示
// 进度条总时长
@riverpod
Duration total(Ref ref) {
  final currentBook = ref.watch(currentBookProvider);
  final currentChapter = ref.watch(currentChapterProvider);
  final notificationSettings = ref.watch(
    appSettingsProvider.select((v) => v.notificationSettings),
  );
  return notificationSettings.progressBarIsChapterProgress
      ? ((currentChapter?.end ?? Duration.zero) -
            (currentChapter?.start ?? Duration.zero))
      : currentBook?.duration ?? Duration.zero;
}

// 进度条当前时长
@riverpod
Stream<Duration> progress(Ref ref) {
  final audioPlayer = ref.watch(audioPlayerProvider);
  final absPlayer = ref.watch(absPlayerProvider);
  final notificationSettings = ref.watch(
    appSettingsProvider.select((v) => v.notificationSettings),
  );
  return audioPlayer.positionStream
      .throttleTime(const Duration(milliseconds: 300))
      .map((position) {
        return notificationSettings.progressBarIsChapterProgress
            ? absPlayer.getPositionInChapter(
                absPlayer.addClippingStart(position),
              )
            : absPlayer.getPositionInBook(absPlayer.addClippingStart(position));
      });
}

// 进度条已加载时长
@riverpod
Stream<Duration> progressBuffered(Ref ref) {
  final audioPlayer = ref.watch(audioPlayerProvider);
  final absPlayer = ref.watch(absPlayerProvider);
  final notificationSettings = ref.watch(
    appSettingsProvider.select((v) => v.notificationSettings),
  );
  return audioPlayer.bufferedPositionStream
      .throttleTime(const Duration(milliseconds: 300))
      .map((position) {
        return notificationSettings.progressBarIsChapterProgress
            ? absPlayer.getPositionInChapter(
                absPlayer.addClippingStart(position),
              )
            : absPlayer.getPositionInBook(absPlayer.addClippingStart(position));
      });
}
