import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shelfsdk/audiobookshelf_api.dart' as shelfsdk;
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:vaani/api/library_item_provider.dart';
import 'package:vaani/constants/hero_tag_conventions.dart';
import 'package:vaani/constants/sizes.dart';
import 'package:vaani/db/available_boxes.dart';
import 'package:vaani/features/downloads/providers/download_manager.dart'
    show
        downloadHistoryProvider,
        downloadManagerProvider,
        isItemDownloadedProvider,
        isItemDownloadingProvider,
        itemDownloadProgressProvider,
        itemStateProvider,
        FileStatus;
import 'package:vaani/features/item_viewer/view/library_item_page.dart';
import 'package:vaani/features/player/providers/abs_provider.dart';
import 'package:vaani/features/settings/api_settings_provider.dart';
import 'package:vaani/globals.dart';
import 'package:vaani/router/router.dart';
import 'package:vaani/shared/extensions/model_conversions.dart';
import 'package:vaani/shared/utils.dart';
import 'package:vaani/shared/utils/custom_dialog.dart';

class LibraryItemActions extends HookConsumerWidget {
  const LibraryItemActions({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(libraryItemProvider(id)).value;
    if (item == null) {
      return const SizedBox.shrink();
    }
    final downloadHistory = ref.watch(downloadHistoryProvider(group: item.id));
    final apiSettings = ref.watch(apiSettingsProvider);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          // play/resume button the same width as image
          LayoutBuilder(
            builder: (context, constraints) {
              return SizedBox(
                width: calculateWidth(context, constraints),
                // a boxy button with icon and text but little rounded corner
                child: _LibraryItemPlayButton(item: item),
              );
            },
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SizedBox(
                  width: constraints.maxWidth * 0.6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // read list button
                      IconButton(
                        onPressed: () {
                          if (!HiveBoxes.playlistBox.values.contains(item.id)) {
                            HiveBoxes.playlistBox.add(item.id);
                          }
                        },
                        icon: const Icon(Icons.playlist_add_rounded),
                      ),
                      // share button
                      IconButton(
                        onPressed: () {
                          appLogger.fine('Sharing');
                          var currentServerUrl =
                              apiSettings.activeServer!.serverUrl;
                          if (!currentServerUrl.hasScheme) {
                            currentServerUrl = Uri.https(
                              currentServerUrl.toString(),
                            );
                          }
                          handleLaunchUrl(
                            Uri.parse(
                              currentServerUrl.toString() +
                                  (Routes.libraryItem.pathParamName != null
                                      ? Routes.libraryItem.fullPath.replaceAll(
                                          ':${Routes.libraryItem.pathParamName!}',
                                          item.id,
                                        )
                                      : Routes.libraryItem.fullPath),
                            ),
                          );
                        },
                        icon: const Icon(Icons.share_rounded),
                      ),
                      LibItemDownButton(item: item),
                      // download button
                      LibItemDownloadButton(item: item),

                      // more button
                      IconButton(
                        onPressed: () {
                          // show the bottom sheet with download history
                          showModalBottomSheet(
                            context: context,
                            builder: (context) {
                              return downloadHistory.when(
                                data: (downloadHistory) {
                                  return Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: ListView.builder(
                                      itemCount: downloadHistory.length,
                                      itemBuilder: (context, index) {
                                        final record = downloadHistory[index];
                                        return ListTile(
                                          title: Text(record.task.filename),
                                          subtitle: Text(
                                            '${record.task.directory}/${record.task.baseDirectory}',
                                          ),
                                          trailing: const Icon(
                                            Icons.open_in_new_rounded,
                                          ),
                                          onLongPress: () {
                                            // show the delete dialog
                                            showDialog(
                                              context: context,
                                              builder: (context) {
                                                return AlertDialog(
                                                  title: const Text('Delete'),
                                                  content: Text(
                                                    'Are you sure you want to delete ${record.task.filename}?',
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () {
                                                        // delete the file
                                                        FileDownloader()
                                                            .database
                                                            .deleteRecordWithId(
                                                              record
                                                                  .task
                                                                  .taskId,
                                                            );
                                                        Navigator.pop(context);
                                                      },
                                                      child: const Text('Yes'),
                                                    ),
                                                    TextButton(
                                                      onPressed: () {
                                                        Navigator.pop(context);
                                                      },
                                                      child: const Text('No'),
                                                    ),
                                                  ],
                                                );
                                              },
                                            );
                                          },
                                          onTap: () async {
                                            // open the file location
                                            final didOpen =
                                                await FileDownloader().openFile(
                                                  task: record.task,
                                                );

                                            if (!didOpen) {
                                              appLogger.warning(
                                                'Failed to open file: ${record.task.filename} at ${record.task.directory}',
                                              );
                                              return;
                                            }
                                            appLogger.fine(
                                              'Opened file: ${record.task.filename} at ${record.task.directory}',
                                            );
                                          },
                                        );
                                      },
                                    ),
                                  );
                                },
                                loading: () => const Center(
                                  child: CircularProgressIndicator(),
                                ),
                                error: (error, stackTrace) =>
                                    Center(child: Text('Error: $error')),
                              );
                            },
                          );
                        },
                        icon: const Icon(Icons.more_vert_rounded),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class LibItemDownButton extends HookConsumerWidget {
  const LibItemDownButton({required this.item, super.key});
  final shelfsdk.LibraryItemExpanded item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      onPressed: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width, // 设置最大宽度
          ),
          builder: (context) {
            return FractionallySizedBox(
              heightFactor: 0.8,
              child: LibItemDownSheet(item.id),
            );
          },
        );
      },
      icon: const Icon(Icons.download_sharp),
    );
  }
}

class LibItemDownSheet extends HookConsumerWidget {
  const LibItemDownSheet(this.libraryItemId, {super.key});
  final String libraryItemId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // final downloadHistory =
    //     ref.watch(downloadHistoryProvider(group: libraryItemId));
    // final downloadManager = ref.watch(downloadManagerProvider);
    // downloadManager.
    // final libraryItem = ref.watch(libraryItemProvider(libraryItemId));
    final state = ref.watch(itemStateProvider(libraryItemId));

    return state.when(
      data: (stateItem) {
        final item = stateItem.item;
        final total = stateItem.files.length;
        final completed = stateItem.files.where((f) => f.isComplete).length;
        final overall = total == 0
            ? 0.0
            : stateItem.files.fold<double>(
                  0.0,
                  (sum, f) =>
                      sum + (f.progress > 0 ? f.progress : 0).clamp(0.0, 1.0),
                ) /
                total;
        return Padding(
          padding: const EdgeInsets.all(AppElementSizes.paddingRegular),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 整体下载进度（实时）
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(S.of(context).bookDownloads),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: LinearProgressIndicator(
                                value: overall,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('${(overall * 100).round()}%'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '已完成 $completed/$total',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () {
                      DialogUtils.showConfirmDialog(
                        context,
                        title: S.of(context).delete,
                        confirmText: S.of(context).delete,
                        content: S
                            .of(context)
                            .deleteDialog(item.media.metadata.title ?? ''),
                        onPressed: () {
                          ref
                              .read(downloadManagerProvider.notifier)
                              .deleteDownloadedItem(item);
                        },
                      );
                    },
                    icon: Icon(Icons.delete_outlined),
                  ),
                  LibItemDownloadButton(item: item),
                ],
              ),
              Expanded(
                child: SuperListView.builder(
                  itemCount: stateItem.files.length,
                  itemBuilder: (context, index) {
                    final fileStatus = stateItem.files[index];
                    return LibItemDownSheetItem(item, fileStatus);
                  },
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(child: Text('Error: $error')),
    );
  }
}

class LibItemDownSheetItem extends HookConsumerWidget {
  const LibItemDownSheetItem(this.item, this.fileStatus, {super.key});
  final shelfsdk.LibraryItemExpanded item;
  final FileStatus fileStatus;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    // 根据状态选择主题色与图标
    late final Color stateColor;
    late final IconData stateIcon;
    if (fileStatus.isComplete) {
      stateColor = colorScheme.primary;
      stateIcon = Icons.check_circle_rounded;
    } else if (fileStatus.isError) {
      stateColor = colorScheme.error;
      stateIcon = Icons.error_outline_rounded;
    } else if (fileStatus.isDownloading) {
      stateColor = colorScheme.tertiary;
      stateIcon = Icons.downloading_rounded;
    } else {
      // 待下载
      stateColor = colorScheme.outline;
      stateIcon = Icons.download_rounded;
    }

    final progress =
        (fileStatus.progress > 0 ? fileStatus.progress : 0.0).clamp(0.0, 1.0);
    final showBar = fileStatus.isDownloading || fileStatus.isComplete;
    final double? barValue =
        fileStatus.isComplete ? 1.0 : (fileStatus.isDownloading ? progress : null);

    return ListTile(
      leading: Icon(stateIcon, color: stateColor),
      title: Text(fileStatus.file.metadata.filename),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text(
            fileStatus.statusText,
            style: TextStyle(color: stateColor, fontSize: 12),
          ),
          if (showBar) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: barValue,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
              backgroundColor: stateColor.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(stateColor),
            ),
          ],
        ],
      ),
    );
  }
}

class LibItemDownloadButton extends HookConsumerWidget {
  const LibItemDownloadButton({super.key, required this.item});

  final shelfsdk.LibraryItemExpanded item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isItemDownloaded = ref.watch(isItemDownloadedProvider(item));
    if (isItemDownloaded.value ?? false) {
      return AlreadyItemDownloadedButton(item: item);
    }
    final isItemDownloading = ref.watch(isItemDownloadingProvider(item.id));

    return isItemDownloading
        ? ItemCurrentlyInDownloadQueue(item: item)
        : IconButton(
            onPressed: () {
              appLogger.fine('Pressed download button');

              ref
                  .read(downloadManagerProvider.notifier)
                  .queueAudioBookDownload(item);
            },
            icon: const Icon(Icons.download_rounded),
          );
  }
}

class ItemCurrentlyInDownloadQueue extends HookConsumerWidget {
  const ItemCurrentlyInDownloadQueue({super.key, required this.item});

  final shelfsdk.LibraryItemExpanded item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref
        .watch(itemDownloadProgressProvider(item.id))
        .value
        ?.clamp(0.05, 1.0);

    if (progress == 1) {
      return AlreadyItemDownloadedButton(item: item);
    }

    const shimmerDuration = Duration(milliseconds: 1000);
    return Stack(
      alignment: Alignment.center,
      children: [
        CircularProgressIndicator(value: progress, strokeWidth: 2),
        const Icon(
              Icons.download,
              // color: Theme.of(context).progressIndicatorTheme.color,
            )
            .animate(onPlay: (controller) => controller.repeat())
            .fade(
              duration: shimmerDuration,
              end: 1,
              begin: 0.6,
              curve: Curves.linearToEaseOut,
            )
            .fade(
              duration: shimmerDuration,
              end: 0.7,
              begin: 1,
              curve: Curves.easeInToLinear,
            ),
      ],
    );
  }
}

class AlreadyItemDownloadedButton extends HookConsumerWidget {
  const AlreadyItemDownloadedButton({super.key, required this.item});

  final shelfsdk.LibraryItemExpanded item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBookPlaying =
        ref.watch(currentBookProvider)?.libraryItemId == item.id;

    return IconButton(
      onPressed: () {
        appLogger.fine('Pressed already downloaded button');
        // manager.openDownloadedFile(item);
        // open popup menu to open or delete the file
        showModalBottomSheet(
          useRootNavigator: false,
          context: context,
          builder: (context) {
            return Padding(
              padding: EdgeInsets.only(
                top: 8.0,
                bottom: (isBookPlaying ? playerMinHeight : 0) + 8,
              ),
              child: DownloadSheet(item: item),
            );
          },
        );
      },
      icon: const Icon(Icons.download_done_rounded),
    );
  }
}

class DownloadSheet extends HookConsumerWidget {
  const DownloadSheet({super.key, required this.item});

  final shelfsdk.LibraryItemExpanded item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // final manager = ref.watch(downloadManagerProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ListTile(
        //   title: const Text('Open'),
        //   onTap: () async {
        //     final didOpen =
        //         await FileDownloader().openFile(
        //       task: manager.getTaskForItem(item),
        //     );

        //     if (!didOpen) {
        //       appLogger.warning(
        //         'Failed to open file: ${item.title}',
        //       );
        //       return;
        //     }
        //     appLogger.fine(
        //       'Opened file: ${item.title}',
        //     );
        //   },
        // ),
        ListTile(
          title: Text(S.of(context).delete),
          leading: const Icon(Icons.delete_rounded),
          onTap: () async {
            // show the delete dialog
            final wasDeleted = await showDialog<bool>(
              useRootNavigator: false,
              context: context,
              builder: (context) {
                return AlertDialog(
                  title: Text(S.of(context).delete),
                  content: Text(
                    S.of(context).deleteDialog(item.media.metadata.title ?? ''),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        // delete the file
                        ref
                            .read(downloadManagerProvider.notifier)
                            .deleteDownloadedItem(item);
                        GoRouter.of(context).pop(true);
                      },
                      child: Text(S.of(context).yes),
                    ),
                    TextButton(
                      onPressed: () {
                        GoRouter.of(context).pop(false);
                      },
                      child: Text(S.of(context).no),
                    ),
                  ],
                );
              },
            );

            if (wasDeleted ?? false) {
              appLogger.fine(
                S.of(context).deleted(item.media.metadata.title ?? ''),
              );
              GoRouter.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    S.of(context).deleted(item.media.metadata.title ?? ''),
                  ),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}

class _LibraryItemPlayButton extends HookConsumerWidget {
  const _LibraryItemPlayButton({required this.item});

  final shelfsdk.LibraryItemExpanded item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentBook = ref.watch(currentBookProvider);
    final book = item.media.asBookExpanded;
    final playing = ref.watch(playerStateProvider.select((v) => v.playing));
    final isCurrentBookSetInPlayer =
        currentBook?.libraryItemId == book.libraryItemId;
    final isPlayingThisBook = playing && isCurrentBookSetInPlayer;

    final userMediaProgress = item.userMediaProgress;
    final isBookCompleted = userMediaProgress?.isFinished ?? false;

    String getPlayDisplayText() {
      // if book is not set to player
      if (!isCurrentBookSetInPlayer) {
        // either play or resume or listen again based on the progress
        if (isBookCompleted) {
          return S.of(context).homeListenAgain;
        }
        // if some progress is made, then 'continue listening'
        if (userMediaProgress?.progress != null) {
          return S.of(context).homeContinueListening;
        }
        return S.of(context).homeStartListening;
      } else {
        // if book is set to player
        if (isPlayingThisBook) {
          return S.of(context).pause;
        }
        return S.of(context).resume;
      }
    }

    return ElevatedButton.icon(
      onPressed: () {
        ref.read(absPlayerProvider.notifier).load(book);
      },
      icon: Hero(
        tag: HeroTagPrefixes.libraryItemPlayButton + book.libraryItemId,
        child: DynamicItemPlayIcon(
          isCurrentBookSetInPlayer: isCurrentBookSetInPlayer,
          isPlayingThisBook: isPlayingThisBook,
          isBookCompleted: isBookCompleted,
        ),
      ),
      label: Text(getPlayDisplayText()),
      style: ElevatedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    );
  }
}

class DynamicItemPlayIcon extends StatelessWidget {
  const DynamicItemPlayIcon({
    super.key,
    required this.isCurrentBookSetInPlayer,
    required this.isPlayingThisBook,
    required this.isBookCompleted,
  });

  final bool isCurrentBookSetInPlayer;
  final bool isPlayingThisBook;
  final bool isBookCompleted;

  @override
  Widget build(BuildContext context) {
    return Icon(
      isCurrentBookSetInPlayer
          ? isPlayingThisBook
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded
          : isBookCompleted
          ? Icons.replay_rounded
          : Icons.play_arrow_rounded,
    );
  }
}
