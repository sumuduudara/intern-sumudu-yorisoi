import 'package:flutter/material.dart';

/// Entirely local. Acknowledging an ambiguous phrase never authorizes AI.
Future<bool> showSafetySupport(
  BuildContext context, {
  bool clarify = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 350),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        backgroundColor: const Color(0xFFFFFAF7),
        titleTextStyle: const TextStyle(
          fontFamily: 'Zen Maru Gothic',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Color(0xFF57413C),
        ),
        title: const Text('安全と相談先（日本）'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Line('今、身の危険がありますか？', heading: true),
              const _Line('119　救急車が必要なとき'),
              const _Line('110　暴力などで警察の助けが必要なとき'),
              const _Line('今すぐ自分や誰かを傷つけそうなとき、すでにけがをしたときは、返事を待たずに緊急通報してください。'),
              const _Line(
                'ひとりで抱えなくて大丈夫です。できれば危険な場所や物から離れ、近くの人に「そばにいてほしい」と伝えてください。',
              ),
              const _Line('気持ちを専門の人に相談する', heading: true),
              const _Line(
                'こころの健康相談統一ダイヤル\n0570-064-556\n受付は地域により異なります。通話料がかかります。050のIP電話からは利用できません。緊急通報用ではありません。',
              ),
              const _Line('このアプリは安全を判断できません。自動で通報したり、位置情報を送ったりしません。'),
              if (clarify)
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('今は安全です。送信前の確認へ'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('閉じる'),
          ),
        ],
      ),
    ) ??
    false;

class _Line extends StatelessWidget {
  const _Line(this.text, {this.heading = false});
  final String text;
  final bool heading;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      header: heading,
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Zen Maru Gothic',
          fontSize: heading ? 17 : 15,
          height: 1.5,
          color: heading ? const Color(0xFF91394C) : const Color(0xFF57413C),
          fontWeight: heading ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    ),
  );
}

class SupportButton extends StatelessWidget {
  const SupportButton({super.key, this.beforeOpen});
  final VoidCallback? beforeOpen;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () {
      if (ModalRoute.of(context)?.isCurrent == false) return;
      beforeOpen?.call();
      showSafetySupport(context);
    },
    style: TextButton.styleFrom(
      backgroundColor: const Color(0xFFFFFAF7),
      foregroundColor: const Color(0xFF91394C),
      minimumSize: const Size(48, 48),
    ),
    child: const Text(
      '緊急・相談先',
      style: TextStyle(
        fontFamily: 'Zen Maru Gothic',
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}
