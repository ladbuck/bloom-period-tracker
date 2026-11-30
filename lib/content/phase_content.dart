import 'package:flutter/material.dart';

import '../logic/cycle_engine.dart';
import '../theme.dart';

class PhaseContent {
  const PhaseContent({
    required this.name,
    required this.emoji,
    required this.color,
    required this.summary,
    required this.tips,
  });

  final String name;
  final String emoji;
  final Color color;
  final String summary;
  final List<String> tips;
}

/// General wellbeing information for each phase. Educational only —
/// bodies differ, and none of this replaces advice from a clinician.
const Map<CyclePhase, PhaseContent> phaseContent = {
  CyclePhase.menstrual: PhaseContent(
    name: 'Period',
    emoji: '🩸',
    color: BloomColors.rose,
    summary:
        'Hormone levels are at their lowest, and the uterine lining is shedding. Energy can dip in the first days.',
    tips: [
      'A heat pad and gentle movement such as walking or stretching can ease cramps.',
      'Iron-rich foods (lentils, leafy greens, eggs) help replace what you lose.',
      'Change pads or tampons regularly, and rest when you need to.',
    ],
  ),
  CyclePhase.follicular: PhaseContent(
    name: 'Follicular phase',
    emoji: '🌱',
    color: BloomColors.lavender,
    summary:
        'Estrogen is rising as your body prepares an egg. Many people feel more energetic and social.',
    tips: [
      'A good time to try new workouts or tackle demanding tasks.',
      'Protein and fibre help keep energy steady through the day.',
      'Notice how your mood and energy change — logging helps you spot patterns.',
    ],
  ),
  CyclePhase.fertile: PhaseContent(
    name: 'Fertile window',
    emoji: '🌼',
    color: BloomColors.teal,
    summary:
        'Ovulation is approaching. Sperm can survive up to 5 days, so the chance of pregnancy is higher now.',
    tips: [
      'Clear, stretchy "egg white" discharge is a common sign of fertile days.',
      'Trying to conceive? This is the best time.',
      'Not trying? Use contraception — predictions are estimates, not protection.',
    ],
  ),
  CyclePhase.ovulation: PhaseContent(
    name: 'Ovulation',
    emoji: '🥚',
    color: BloomColors.tealDeep,
    summary:
        'An egg is likely being released today. This is your estimated peak fertility day.',
    tips: [
      'Some people feel a mild one-sided twinge (mittelschmerz).',
      'Basal body temperature usually rises slightly after ovulation.',
      'Libido is often higher around ovulation.',
    ],
  ),
  CyclePhase.luteal: PhaseContent(
    name: 'Luteal phase',
    emoji: '🌙',
    color: BloomColors.amber,
    summary:
        'Progesterone rises after ovulation. Later in this phase you may notice PMS such as bloating or mood changes.',
    tips: [
      'Regular meals and less salt and caffeine can ease bloating and irritability.',
      'Prioritise sleep — it often feels harder before a period.',
      'Magnesium-rich foods (nuts, seeds, dark chocolate) may help with cravings.',
    ],
  ),
  CyclePhase.unknown: PhaseContent(
    name: 'Getting started',
    emoji: '🌸',
    color: BloomColors.rose,
    summary:
        'Log your period to see which phase you are in and get predictions for the months ahead.',
    tips: [
      'Tap "Log period" when your period starts.',
      'Add past periods in the calendar for more accurate predictions.',
      'Log symptoms daily to discover your patterns.',
    ],
  ),
};

String chanceLabel(PregnancyChance c) {
  switch (c) {
    case PregnancyChance.low:
      return 'Low';
    case PregnancyChance.medium:
      return 'Medium';
    case PregnancyChance.high:
      return 'High';
  }
}

Color chanceColor(PregnancyChance c) {
  switch (c) {
    case PregnancyChance.low:
      return BloomColors.muted;
    case PregnancyChance.medium:
      return BloomColors.teal;
    case PregnancyChance.high:
      return BloomColors.tealDeep;
  }
}
