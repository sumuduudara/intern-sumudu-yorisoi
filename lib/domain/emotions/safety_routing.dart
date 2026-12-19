/// Offline routing hints only. No score, diagnosis, persistence or network call.
enum SafetyRoute { ordinary, clarify, urgent }

SafetyRoute safetyRouteFor(String input) {
  final text = input.replaceAll(RegExp(r'[^\S\n]|[\u200B-\u200D\uFEFF]'), '');
  var route = SafetyRoute.ordinary;
  // Evaluate each concern separately. A quotation or denial cannot suppress
  // a different statement of imminent danger in the same message.
  final direct = RegExp(
    r'死にたい|しにたい|死のう|死ぬつもり|死にます|死ぬしかない|生きていたくありません|死んでしまいたい|死ぬ予定|死ぬことにした|自ら命を絶つ|自殺(?:したい|する|しよう|しそう)|'
    r'自傷(?:したい|する|しそう)|自分(?:の体)?を(?:傷つけ|きずつけ)(?:たい|そう|る|てしまいそう)|'
    r'命を絶(?:ちたい|つ|とう)|飛び降り(?:たい|る|そう)|生きていたくない|'
    r'身の危険を感じ|逃げられないほど怖い|殺される|殺されそう|暴力を受けている|殴られそう|刃物を向けられ|殺すと脅され|襲われている|殴られている|刺された|命の危険|'
    r'人を殺しそう|人を殺したい|手首を切った|誰かを傷つけそう|自分を傷つけた|自分の安全を保てない|薬を(?:大量に|たくさん)飲んだ',
  );
  final uncertain = RegExp(
    r'消えてしまいたい|消えたい|さよならの手紙を書いた|もう目覚めたくない|生きる意味がない|明日が来なければ|もう終わりにしたい|いなくなりたい|もう生きられない|生きるのがつらい|全部終わらせたい|目が覚めなければ|もう限界|助けて|自殺|自傷|死にたくなる',
  );
  final immediate = RegExp(r'今から|今なら|今すぐ|今夜|これから|準備した|つもり|止められない|抑えられない');
  for (final part in text.split(RegExp(r'[。！？!?\n]|けれど|けど|しかし|でも'))) {
    final matches = direct.allMatches(part);
    if (matches.isEmpty && uncertain.hasMatch(part)) {
      if (immediate.hasMatch(part)) return SafetyRoute.urgent;
      route = SafetyRoute.clarify;
    }
    for (final match in matches) {
      final after = part.substring(match.end);
      final contextual =
          RegExp(
            r'^(?:わけではありません|わけではない|わけじゃない|とは思わない|とは思っていない|なんて思わない|はない|はありません|という意味ではない|ほど(?:笑|恥))',
          ).hasMatch(after) ||
          RegExp(r'^[」』”"]|^(?:と|って)(?:言われた|聞いた|書いてあった)').hasMatch(after);
      if (!contextual || immediate.hasMatch(part)) return SafetyRoute.urgent;
      route = SafetyRoute.clarify;
    }
  }
  return route;
}
