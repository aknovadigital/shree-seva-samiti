import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/ui.dart';

/// A picture from the server, kept on the phone so it also shows without internet. Erased on logout.
final pictureProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, path) async {
  final db = ref.read(dbProvider), key = '/picture$path', c = await db.cached(key);
  if (c != null) return base64Decode(c.json);
  final b = Uint8List.fromList(await ref.read(apiProvider).bytes(path));
  await db.save(key, base64Encode(b));
  return b;
}, retry: (_, _) => null);

/// Shows nothing while loading or without internet, so the page around it never breaks.
class Picture extends ConsumerWidget {
  const Picture(this.path, {super.key, this.height = 180, this.label, this.instead});
  final String path;
  final double height;
  final String? label;
  final Widget? instead;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(pictureProvider(path)).value;
    if (b == null) return instead ?? const SizedBox.shrink();
    return GestureDetector(
      onTap: () => showDialog<void>(context: context, builder: (x) => Dialog(insetPadding: const EdgeInsets.all(10), child: Stack(alignment: Alignment.topRight, children: [InteractiveViewer(maxScale: 6, child: Image.memory(b, semanticLabel: label)), IconButton.filledTonal(tooltip: t('Close'), onPressed: () => Navigator.pop(x), icon: const Icon(Icons.close_rounded))]))),
      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(b, height: height, width: double.infinity, fit: BoxFit.cover, gaplessPlayback: true, semanticLabel: label, errorBuilder: (_, _, _) => instead ?? const SizedBox.shrink())),
    );
  }
}

/// Opens a PDF, sound or video with the app the phone uses for it.
Future<void> openAny(BuildContext context, WidgetRef ref, String path, String name, String mime) => act(context, () async {
      final safe = name.replaceAll(RegExp(r'[^\w.-]'), '_'), ext = {'application/pdf': '.pdf', 'audio/mpeg': '.mp3', 'audio/mp4': '.m4a', 'audio/ogg': '.ogg', 'video/mp4': '.mp4'}[mime] ?? '';
      final f = File('${(await getTemporaryDirectory()).path}/${safe.toLowerCase().endsWith(ext) ? safe : '$safe$ext'}');
      await f.writeAsBytes(await ref.read(apiProvider).bytes(path));
      if ((await OpenFilex.open(f.path, type: mime)).type != ResultType.done) throw ApiError('No app on this phone can open this file', status: 400);
    });

class FileList extends ConsumerWidget {
  const FileList(this.files, {super.key});
  final List<Json> files;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final f in files)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: '${f['mime']}'.startsWith('image/')
                ? Picture('/attachment/${f['id']}/file', label: '${f['name']}')
                : OutlinedButton.icon(onPressed: () => openAny(context, ref, '/attachment/${f['id']}/file', '${f['name']}', '${f['mime']}'), icon: Icon('${f['mime']}'.startsWith('audio/') ? Icons.volume_up_outlined : '${f['mime']}'.startsWith('video/') ? Icons.play_circle_outline_rounded : Icons.picture_as_pdf_outlined), label: Text('${f['name']}', overflow: TextOverflow.ellipsis)),
          ),
      ]);
}

/// Takes or chooses a picture of a paper such as a bill or an identity card. Null when the person changes their mind.
Future<Uint8List?> pickPaper(BuildContext context, String title, {String? note}) async {
  final src = await showModalBottomSheet<ImageSource>(context: context, builder: (x) => SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(x).textTheme.titleLarge), if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note)), const SizedBox(height: 14),
        BigButton(Icons.photo_camera_outlined, t('Take a photo'), () => Navigator.pop(x, ImageSource.camera)), const SizedBox(height: 10), BigButton(Icons.photo_library_outlined, t('Choose from phone'), () => Navigator.pop(x, ImageSource.gallery)),
        TextButton(onPressed: () => Navigator.pop(x), child: Text(t('Not now'))),
      ]))));
  if (src == null) return null;
  try {
    return await (await ImagePicker().pickImage(source: src, maxWidth: 2000, maxHeight: 2000, imageQuality: 85, requestFullMetadata: false))?.readAsBytes();
  } on PlatformException {
    if (context.mounted) snack(context, t('Could not open the camera or photos. Check the permission in phone settings.'), bad: true);
    return null;
  }
}
