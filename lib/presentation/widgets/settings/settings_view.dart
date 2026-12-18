import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../services/settings/audio_preferences.dart';

const settingsAssets = 'assets/images/settings/';
const _ink = Color(0xFF4E3B36),
    _muted = Color(0xFF7A635C),
    _pink = Color(0xFFBF5D67);
TextStyle _text(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _ink,
  double? height,
}) => TextStyle(
  fontFamily: 'Zen Maru Gothic',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
);

/// Original Figma 05 Settings (2:175). Only data/callbacks come from the screen.
class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.audio,
    required this.loggingOut,
    required this.logoutError,
    required this.nicknameController,
    required this.nicknameEditable,
    required this.savingNickname,
    required this.nicknameMessage,
    required this.onSaveNickname,
    required this.onNicknameChanged,
    required this.onBack,
    required this.onLogout,
    required this.onPrivacy,
    required this.onInformation,
  });
  final AudioPreferences audio;
  final bool loggingOut;
  final String? logoutError, nicknameMessage;
  final TextEditingController nicknameController;
  final bool nicknameEditable, savingNickname;
  final VoidCallback onSaveNickname;
  final ValueChanged<String> onNicknameChanged;
  final VoidCallback? onBack, onLogout;
  final VoidCallback onPrivacy, onInformation;
  Widget _svg(String name, double size) => SvgPicture.asset(
    '$settingsAssets$name.svg',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
  Widget _tile(String name, Color color) => Container(
    width: 42,
    height: 42,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(15),
    ),
    child: _svg(name, 22),
  );
  Widget _label(String ja, String en) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        ja,
        style: _text(15, weight: FontWeight.w700, height: 22 / 15),
      ),
      Text(
        en,
        style: _text(11, color: _muted, height: 16 / 11),
      ),
    ],
  );
  Widget _card(List<Widget> children) => Container(
    decoration: const BoxDecoration(
      boxShadow: [
        BoxShadow(
          color: Color(0x1A966E63),
          blurRadius: 30,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
  Widget _divider() =>
      const SizedBox(height: 1.5, child: CustomPaint(painter: _SettingsDash()));
  Widget _nickname(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: LayoutBuilder(
      builder: (c, constraints) {
        final field = Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerRight,
          decoration: BoxDecoration(
            color: const Color(0xFFFDF9F6),
            border: Border.all(color: const Color(0xFFF1E6DF), width: 1.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: TextField(
            key: const Key('settings-nickname'),
            controller: nicknameController,
            readOnly: !nicknameEditable,
            textAlign: TextAlign.right,
            textInputAction: TextInputAction.done,
            maxLines: 1,
            textAlignVertical: TextAlignVertical.center,
            onChanged: onNicknameChanged,
            style: _text(15, weight: FontWeight.w700),
            onSubmitted: nicknameEditable ? (_) => onSaveNickname() : null,
            decoration: InputDecoration(
              hintText: '未設定',
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              suffixIconConstraints: const BoxConstraints(
                minWidth: 28,
                maxWidth: 28,
              ),
              suffixIcon: savingNickname
                  ? const Padding(
                      padding: EdgeInsets.all(5),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : nicknameEditable
                  ? IconButton(
                      key: const Key('settings-nickname-save'),
                      tooltip: 'ニックネームを保存',
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      color: _pink,
                      onPressed: onSaveNickname,
                      icon: const Icon(Icons.check_rounded),
                    )
                  : null,
            ),
          ),
        );
        final label = Row(
          children: [
            _tile('nickname', const Color(0xFFFBE1E1)),
            const SizedBox(width: 14),
            Expanded(child: _label('ニックネーム', 'Nickname')),
          ],
        );
        if (constraints.maxWidth < 290 ||
            MediaQuery.textScalerOf(context).scale(15) > 19) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [label, const SizedBox(height: 8), field],
          );
        }
        return Row(
          children: [
            _tile('nickname', const Color(0xFFFBE1E1)),
            const SizedBox(width: 14),
            SizedBox(width: 100, child: _label('ニックネーム', 'Nickname')),
            const SizedBox(width: 14),
            Expanded(child: field),
          ],
        );
      },
    ),
  );
  Widget _volume() => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Tooltip(
              message: audio.muted ? 'ミュートを解除' : 'ミュート',
              child: _AudioToggle(
                key: const Key('settings-mute'),
                label: 'ミュート',
                value: audio.muted,
                onTap: audio.loaded ? () => audio.setMuted(!audio.muted) : null,
                child: _tile('volume', const Color(0xFFE1ECFA)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: _label('音量', 'Volume')),
            Text(
              '${(audio.volume * 100).round()}%',
              style: _text(15, weight: FontWeight.w900, color: _pink),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 24,
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 8,
                      trackShape: const _FullWidthTrack(),
                      thumbShape: SliderComponentShape.noThumb,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 20,
                      ),
                      activeTrackColor: const Color(0xFFD97C84),
                      inactiveTrackColor: const Color(0xFFF7E3E3),
                    ),
                    child: Slider(
                      key: const Key('settings-volume'),
                      padding: EdgeInsets.zero,
                      value: audio.volume,
                      divisions: 100,
                      label: '${(audio.volume * 100).round()}%',
                      semanticFormatterCallback: (v) =>
                          '音量 ${(v * 100).round()}パーセント',
                      onChanged: audio.loaded
                          ? (v) => audio.setVolume(v)
                          : null,
                    ),
                  ),
                ),
                Positioned(
                  left: constraints.maxWidth * audio.volume - 20,
                  top: -6,
                  width: 40,
                  height: 40,
                  child: IgnorePointer(
                    child: Image.asset(
                      '${settingsAssets}slider_knob.png',
                      width: 40,
                      height: 40,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 14),
          child: Text(
            audio.muted ? 'ミュート中 · 音符で解除' : '音符をタップしてミュート',
            style: _text(10, color: _muted, height: 1.4),
          ),
        ),
      ],
    ),
  );
  Widget _autoplay() => _AudioToggle(
    key: const Key('settings-autoplay'),
    label: '自動再生',
    value: audio.autoPlay,
    onTap: audio.loaded ? () => audio.setAutoPlay(!audio.autoPlay) : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          _tile('autoplay', const Color(0xFFFBE8D3)),
          const SizedBox(width: 14),
          Expanded(child: _label('自動再生', 'Auto Play')),
          Text(audio.autoPlay ? 'ON' : 'OFF', style: _text(12, color: _pink)),
          const SizedBox(width: 8),
          Container(
            width: 58,
            height: 34,
            padding: const EdgeInsets.all(4),
            alignment: audio.autoPlay
                ? Alignment.centerRight
                : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: audio.autoPlay ? null : const Color(0xFFF1DCDD),
              gradient: audio.autoPlay
                  ? const LinearGradient(
                      colors: [Color(0xFFD97C84), Color(0xFFBF5D67)],
                    )
                  : null,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
              child: _svg('toggle_heart', 12),
            ),
          ),
        ],
      ),
    ),
  );
  Widget _link(
    String icon,
    Color color,
    String ja,
    String en,
    VoidCallback action,
  ) => InkWell(
    onTap: action,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          _tile(icon, color),
          const SizedBox(width: 14),
          Expanded(child: _label(ja, en)),
          _svg('chevron', 18),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFBF5EF),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Image.asset(
                '${settingsAssets}background.png',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x8CFBF5EF),
                        Color(0x26FBF5EF),
                        Color(0x00FBF5EF),
                      ],
                      stops: [0, .4, .7],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 54, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x24966E63),
                                offset: Offset(0, 6),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: IconButton(
                            tooltip: '戻る',
                            onPressed: onBack,
                            icon: _svg('back', 21),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '設定',
                                style: _text(
                                  24,
                                  weight: FontWeight.w900,
                                  height: 35 / 24,
                                ),
                              ),
                              Text('Settings', style: _text(13, color: _muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    _card([
                      _nickname(context),
                      _divider(),
                      _volume(),
                      _divider(),
                      _autoplay(),
                    ]),
                    if (nicknameMessage != null) ...[
                      const SizedBox(height: 6),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          nicknameMessage!,
                          key: const Key('settings-nickname-message'),
                          style: _text(12, color: _pink),
                        ),
                      ),
                    ],
                    if (audio.error != null) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          audio.error!,
                          key: const Key('settings-storage-error'),
                          style: _text(12, color: _pink),
                        ),
                      ),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () => audio.load(retry: true),
                            child: const Text('読み込みを再試行'),
                          ),
                          TextButton(
                            onPressed: () => audio.save(),
                            child: const Text('現在の設定を保存'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    _card([
                      _link(
                        'privacy',
                        const Color(0xFFE4F1E0),
                        'プライバシー情報',
                        'Privacy information',
                        onPrivacy,
                      ),
                      _divider(),
                      _link(
                        'information',
                        const Color(0xFFFBE4EA),
                        'アプリ情報',
                        'App information',
                        onInformation,
                      ),
                    ]),
                    const SizedBox(height: 16),
                    Container(
                      decoration: const BoxDecoration(
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x1A966E63),
                            blurRadius: 20,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: OutlinedButton(
                        onPressed: onLogout,
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.standard,
                          backgroundColor: Colors.white,
                          foregroundColor: _pink,
                          minimumSize: const Size(double.infinity, 56),
                          side: const BorderSide(
                            color: Color(0xFFF1E6DF),
                            width: 1.5,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            _svg('logout', 18),
                            Text(
                              loggingOut ? 'ログアウト中...' : 'ログアウト',
                              style: _text(
                                15,
                                weight: FontWeight.w700,
                                color: _pink,
                              ),
                            ),
                            Text('· Log out', style: _text(13, color: _muted)),
                          ],
                        ),
                      ),
                    ),
                    if (logoutError != null)
                      Text(
                        logoutError!,
                        key: const Key('settings-logout-error'),
                        style: _text(12, color: _pink),
                      ),
                    if (onLogout == null && !loggingOut)
                      Text(
                        'UIプレビューのためログアウトは利用できません。',
                        style: _text(11, color: _muted),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      'Yorisoi ｜ あなたのこころに、やさしい居場所を。',
                      textAlign: TextAlign.center,
                      style: _text(11, color: _muted, height: 16 / 11),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SettingsDash extends CustomPainter {
  const _SettingsDash();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFF3E7E1)
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, .75),
        Offset((x + 4).clamp(0, size.width), .75),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_SettingsDash old) => false;
}

class _FullWidthTrack extends RoundedRectSliderTrackShape {
  const _FullWidthTrack();
  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) => Rect.fromLTWH(
    offset.dx,
    offset.dy + (parentBox.size.height - 8) / 2,
    parentBox.size.width,
    8,
  );
}

class _AudioToggle extends StatefulWidget {
  const _AudioToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    required this.child,
  });
  final String label;
  final bool value;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_AudioToggle> createState() => _AudioToggleState();
}

class _AudioToggleState extends State<_AudioToggle> {
  bool _highlight = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return FocusableActionDetector(
      enabled: enabled,
      onShowFocusHighlight: (value) => setState(() => _highlight = value),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        label: widget.label,
        toggled: widget.value,
        enabled: enabled,
        onTap: widget.onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: enabled && _highlight
                  ? Border.all(color: _pink, width: 2)
                  : null,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
