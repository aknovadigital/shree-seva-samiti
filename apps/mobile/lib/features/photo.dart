import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Saved on the phone with the card, so the photo also shows without internet. Erased on logout.
final photoProvider = FutureProvider.autoDispose.family<Uint8List?, (String, String)>((ref, k) async {
  final db = ref.read(dbProvider), key = '/photo/${k.$1}/${k.$2}', c = await db.cached(key);
  if (c != null) return base64Decode(c.json);
  final b = Uint8List.fromList(await ref.read(apiProvider).bytes('/passengers/${k.$1}/photo'));
  await db.save(key, base64Encode(b));
  return b;
}, retry: (_, _) => null);

class YatriPhoto extends ConsumerWidget {
  const YatriPhoto(this.p, {super.key, this.width = 64, this.height = 80});
  final Json p;
  final double width, height;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = p['photo_at'] == null ? null : ref.watch(photoProvider((p['id'], '${p['photo_at']}'))).value;
    return ClipRRect(borderRadius: BorderRadius.circular(10), child: Container(width: width, height: height, color: C.sand, child: b == null ? const Icon(Icons.person_rounded, color: C.gold, size: 34) : Image.memory(b, fit: BoxFit.cover, gaplessPlayback: true, semanticLabel: '${t('Photo of')} ${p['full_name']}')));
  }
}

/// The server names the file after the yatri number, for example 101.jpg.
Future<void> changePhoto(BuildContext context, WidgetRef ref, Json p, {Future<void> Function()? after}) async {
  final src = await showModalBottomSheet<String>(context: context, builder: (x) => SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${t('Photo of')} ${p['full_name']}', style: Theme.of(x).textTheme.titleLarge), const SizedBox(height: 4), Text(t('Use a clear photo of the face, without a cap or dark glasses.')), const SizedBox(height: 14),
        BigButton(Icons.photo_camera_outlined, t('Take a photo'), () => Navigator.pop(x, 'camera')), const SizedBox(height: 10), BigButton(Icons.photo_library_outlined, t('Choose from phone'), () => Navigator.pop(x, 'gallery')),
        if (p['photo_at'] != null) TextButton(onPressed: () => Navigator.pop(x, 'remove'), child: Text(t('Remove photo'), style: const TextStyle(color: C.error))),
      ]))));
  if (src == null || !context.mounted) return;
  final api = ref.read(apiProvider), path = '/passengers/${p['id']}/photo', cards = ref.read(dataProvider('/my/cards').notifier);
  await act(context, () async {
    if (src == 'remove') {
      await api.delete(path);
    } else {
      final XFile? f;
      try {
        f = await ImagePicker().pickImage(source: src == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 1200, maxHeight: 1600, imageQuality: 88, requestFullMetadata: false);
      } on PlatformException {
        throw ApiError('Could not open the camera or photos. Check the permission in phone settings.', status: 400);
      }
      if (f == null) return;
      final r = await api.upload(path, await f.readAsBytes(), 'photo.jpg') as Json;
      if (context.mounted) snack(context, '${t('Photo saved')} (${r['file']})');
    }
    await cards.refresh();
    await after?.call();
  });
}

class PhotoButton extends ConsumerWidget {
  const PhotoButton(this.p, {super.key});
  final Json p;
  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(onPressed: () => changePhoto(context, ref, p), icon: const Icon(Icons.add_a_photo_outlined), label: Text(t(p['photo_at'] == null ? 'Add photo' : 'Change photo')));
}
