import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Keep the same margins as the 390px Home layout on every route.
const _dialogBounds = BoxConstraints(maxWidth: 350);
const _dialogInsets = EdgeInsets.symmetric(horizontal: 20, vertical: 24);

Future<T?> _privacyDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  const ink = Color(0xFF57413C);
  const rose = Color(0xFFAA465A);
  final theme = Theme.of(context);
  return showDialog<T>(
    context: context,
    builder: (context) => Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: rose,
          onPrimary: Colors.white,
          surface: const Color(0xFFFFFAF7),
          surfaceContainerHigh: const Color(0xFFFFFAF7),
          onSurface: ink,
          onSurfaceVariant: ink,
        ),
        textTheme: theme.textTheme.apply(
          fontFamily: 'Zen Maru Gothic',
          bodyColor: ink,
          displayColor: ink,
        ),
      ),
      child: Builder(builder: builder),
    ),
  );
}

Future<void> showPrivacyDocuments(BuildContext context) => _privacyDialog<void>(
  context: context,
  builder: (context) => SimpleDialog(
    constraints: _dialogBounds,
    insetPadding: _dialogInsets,
    title: const Text('プライバシー情報'),
    children: [
      for (final entry in const {
        'プライバシーポリシー': 'docs/privacy_policy_draft.md',
        '利用規約': 'docs/terms_of_service_draft.md',
      }.entries)
        SimpleDialogOption(
          onPressed: () {
            final document = rootBundle.loadString(entry.value, cache: false);
            _privacyDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                constraints: _dialogBounds,
                insetPadding: _dialogInsets,
                titlePadding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                title: Wrap(
                  key: const Key('legal-document-title'),
                  children: [Text(entry.key), const Text('（草案）')],
                ),
                content: FutureBuilder<String>(
                  future: document,
                  builder: (_, snapshot) => snapshot.hasError
                      ? const Text('文書を読み込めません。開き直してください。')
                      : snapshot.hasData
                      ? SingleChildScrollView(
                          key: const Key('legal-document-body'),
                          child: Text(
                            snapshot.requireData.replaceFirst(
                              '${entry.key}（草案）\n\n',
                              '',
                            ),
                            style: const TextStyle(height: 1.6),
                          ),
                        )
                      : const Center(child: CircularProgressIndicator()),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('文書を閉じる'),
                  ),
                ],
              ),
            );
          },
          child: Text('${entry.key}（草案）'),
        ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Text('メンター・法務の承認前です。正式な公開URLはまだ登録されていません。'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('閉じる'),
      ),
    ],
  ),
);

Future<bool> confirmProcessing(
  BuildContext context, {
  required bool voice,
}) async =>
    await _privacyDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: _dialogBounds,
        insetPadding: _dialogInsets,
        scrollable: true,
        titlePadding: MediaQuery.sizeOf(context).width < 330
            ? const EdgeInsets.fromLTRB(16, 24, 16, 0)
            : null,
        title: Text(voice ? '音声入力の前に' : '気持ちを送信する前に'),
        content: Text(
          voice
              ? 'マイクを使うと、送信ボタンを押す前でも音声が端末やブラウザの音声認識サービスに送られ、保存される場合があります。個人情報や秘密は話さず、開発中は架空の例文のみお使いください。文字でも入力できます。'
              : '気持ちを分類するために入力文を Google の Gemini に送信します。外部での保存や人による確認の可能性があります。開発中は架空の例文のみを使い、個人情報・病歴・秘密は送らないでください。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            key: const Key('confirm-processing'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(voice ? '音声入力を始める' : '送信する'),
          ),
        ],
      ),
    ) ??
    false;
