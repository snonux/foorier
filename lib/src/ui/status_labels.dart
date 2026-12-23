import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_source.dart';
import '../state/providers.dart';
import 'panel.dart';

/// Text on a dark pill, readable over any picture.
class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 520),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    decoration: BoxDecoration(color: PanelStyle.background, borderRadius: BorderRadius.circular(20)),
    child: Text(text, textAlign: TextAlign.center, style: PanelStyle.body),
  );
}

/// The name of whatever just changed, for a moment.
class NoticeLabel extends ConsumerStatefulWidget {
  const NoticeLabel({super.key});

  @override
  ConsumerState<NoticeLabel> createState() => _NoticeLabelState();
}

class _NoticeLabelState extends ConsumerState<NoticeLabel> {
  Timer? _hide;
  bool _visible = false;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(noticeProvider, (_, notice) {
      if (notice == null) return;
      _hide?.cancel();
      setState(() => _visible = true);
      _hide = Timer(const Duration(milliseconds: 1600), () => setState(() => _visible = false));
    });
    final notice = ref.watch(noticeProvider);
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: Duration(milliseconds: _visible ? 80 : 400),
      child: notice == null ? const SizedBox.shrink() : _Pill(notice.text),
    );
  }
}

/// Stays as long as there is a reason: capture failed, or nothing is heard.
class SoundHint extends ConsumerStatefulWidget {
  const SoundHint({super.key});

  @override
  ConsumerState<SoundHint> createState() => _SoundHintState();
}

class _SoundHintState extends ConsumerState<SoundHint> {
  late final Timer _check = Timer.periodic(const Duration(seconds: 1), (_) => _update());
  String? _text;

  @override
  void initState() {
    super.initState();
    _check;
  }

  @override
  void dispose() {
    _check.cancel();
    super.dispose();
  }

  void _update() {
    final engine = ref.read(audioEngineProvider), source = ref.read(visualizerProvider).source;
    final silent = engine.frame.silentFor;
    // Between 6 and 20 seconds: long enough not to appear between two songs,
    // and gone again for those who simply have no music on.
    final quiet = engine.running && source == SoundSource.system && silent > 6 && silent < 20;
    final android = defaultTargetPlatform == TargetPlatform.android;
    final next =
        engine.problem.value ??
        (quiet
            ? android
                  ? 'No sound arrives. If music is playing, its app blocks capture: try the microphone.'
                  : 'Nothing is playing'
            : null);
    if (next != _text) setState(() => _text = next);
  }

  @override
  Widget build(BuildContext context) => _text == null ? const SizedBox.shrink() : _Pill(_text!);
}
