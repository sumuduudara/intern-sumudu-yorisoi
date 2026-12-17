import '../../../domain/emotions/emotion_analysis_result.dart';

/// Editorial copy follows the main emotion, not a blanket per-pet assumption.
class StoryEmotionMessage {
  const StoryEmotionMessage(
    this.heading,
    this.english,
    this.message,
    this.messageEnglish,
  );
  final String heading, english, message, messageEnglish;
  static StoryEmotionMessage forEmotion(
    EmotionCategory emotion,
  ) => switch (emotion) {
    EmotionCategory.sad => const StoryEmotionMessage(
      '悲しい日も、\nあなたのお話を',
      'A story for a sad day.',
      '悲しい日は、結末を急がなくていいよ。あなたが主人公のお話を、ねこがそっと届けます。',
      'No need to rush a sad day. Cat tells a story with you at its heart.',
    ),
    EmotionCategory.lonely => const StoryEmotionMessage(
      '小さなつながりを、\nお話の中で',
      'A little connection.',
      '寂しい夜にも、あなたの居場所を大切に。ねこが語る物語で、小さなつながりを見つけよう。',
      'Your place matters. Find a small connection in a story told by Cat.',
    ),
    EmotionCategory.anxious => const StoryEmotionMessage(
      '次の一歩は、\nあなたのペースで',
      'At your own pace.',
      '先が気になる日も、急がなくていいよ。うさぎと、あなたが選ぶ一歩のお話へ。',
      'You can take your time. Rabbit tells a story about a step you choose.',
    ),
    EmotionCategory.stressed => const StoryEmotionMessage(
      'たくさんのことに、\n小さな余白を',
      'A little room to rest.',
      'いろいろ重なる日には、ひと休みのお話を。うさぎが、あなたの時間にそっと寄り添います。',
      'On a busy day, make room for a story. Rabbit keeps you company.',
    ),
    EmotionCategory.angry => const StoryEmotionMessage(
      'その気持ちにも、\n大切な理由がある',
      'Your feelings matter.',
      '怒った気持ちを、なかったことにしなくていいよ。いぬが語る、あなたの思いを大切にするお話です。',
      'You need not erase anger. Dog tells a story that respects your voice.',
    ),
    EmotionCategory.happy => const StoryEmotionMessage(
      'うれしい今日を、\nあなたの大きさで',
      'Enjoy your little joy.',
      '小さなうれしさも、大きな喜びも。いぬと一緒に、あなたが見つける楽しさを味わおう。',
      'Joy can be small or big. Enjoy what you discover in a story told by Dog.',
    ),
    EmotionCategory.calm => const StoryEmotionMessage(
      'いまの穏やかさを、\nそのままに',
      'Stay with this calm.',
      '穏やかな時間を、急いで変えなくてもいいよ。イルカが語る、あなたの静かな物語へ。',
      'There is no need to change this calm. Dolphin tells your quiet story.',
    ),
    EmotionCategory.other => const StoryEmotionMessage(
      '名前のない気持ちも、\nそのままで',
      'No label needed.',
      '気持ちが一つに決まらなくても大丈夫。イルカと、あなたが選ぶ物語をゆっくり聴こう。',
      'Feelings need not fit one label. Take your time with Dolphin’s story.',
    ),
  };
}
