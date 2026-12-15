class RuleSection {
  final String title;
  final List<String> points;

  const RuleSection(this.title, this.points);
}

class ModeRules {
  // Mode names must match the labels in game_modes.dart exactly.
  static const Map<String, List<RuleSection>> byMode = {
    'FULL MAP': [
      RuleSection('Match eligibility', [
        'Minimum 30 level players are allowed to participate in Ranzowin matches. Low-level players will be kicked immediately.',
        'Unregistered players are not allowed. Inviting unregistered players leads to penalties or no rewards.',
      ]),
      RuleSection('Gameplay recording', [
        'Record your gameplay. You must be asked to provide POV or recordings.',
      ]),
      RuleSection('Headshot limit', [
        'The maximum headshot percentage of every player should not be more than 80% in CS Career. Players above this limit will be kicked immediately.',
      ]),
      RuleSection('Room and matchmaking', [
        'Free Fire maps must be downloaded by the player before the match starts.',
        'Room ID and password will be shared 5 minutes before the match start time.',
        'Join the match as soon as possible. If you do not enter on time, Ranzowin cannot refund your coins.',
        'Once you join the custom room, do not keep changing your position. Otherwise, the host will kick you out.',
      ]),
      RuleSection('Match rules', [
        'Healing Battle is allowed.double vector not allowed.vehecle and horse not allowed. teamup not allowed.',
        'In Duo/Squad matches, only the captain has to pay the fees.',
      ]),
      RuleSection('Notifications', [
        'Always allow Ranzowin sound notifications on your device so you remember the match on time.',
        'If the match is late, we will send you a notification. Please confirm once on Instagram Help Support.',
        'Room ID and password will be shown in the notification and My Contest section once they are updated by the Ranzowin team.',
      ]),
      RuleSection('Match timing', [
        'The match will start at the exact time. If the time changes, we will inform you through a notification.',
      ]),
      RuleSection('Fair play', [
        'Using hacks, griefing, teaming, or violating rules in Ranzowin matches is strictly prohibited. Violations will lead to no rewards or even an account ban.',
        'Do not share the match room ID and password with anyone. Strict action will be taken if this happens.',
        'Abusing in custom room chats or anywhere on the Ranzowin platform will result in removal from the match.',
        'If you suspect cheating, capture proof and report it to Ranzowin. Ranzowin never tolerates cheating.',
      ]),
    ],
    'CS 1 VS 1': [
      RuleSection('Clash Squad rules', [
        'Clash Squad mein round-by-round you will play alone against your opponent.',
        'Grenades, smoke grenades, flashbangs, and flashfreeze grenades are not allowed.',
        'Healing Battle is not allowed.',
      ]),
    ],
    'CS 2 VS 2': [
      RuleSection('Clash Squad rules', [
        'In Clash Squad, a team of 2 players plays against another team of 2 players.',
        'Grenades, smoke grenades, flashbangs, and flashfreeze grenades are not allowed.',
        'Healing Battle is not allowed.',
      ]),
    ],
    'CS 4 VS 4': [
      RuleSection('Clash Squad rules', [
        'In Clash Squad, a team of 4 players plays against another team of 4 players.',
        'Grenades, smoke grenades, flashbangs, and flashfreeze grenades are not allowed.',
        'Healing Battle is not allowed.',
      ]),
    ],
    'LW 1 VS 1': [
      RuleSection('Lone Wolf rules', [
        'In Lone Wolf, you play alone against your opponent.',
      ]),
    ],
    'LW 2 VS 2': [
      RuleSection('Lone Wolf rules', [
        'In Lone Wolf, a team of 2 players plays against another team of 2 players.',
      ]),
    ],
  };

  // Rules that apply to every mode.
  static const List<RuleSection> common = [
    RuleSection('Room and join', [
      'Room ID and password are shown in the app only after joining. Do not share them with anyone.',
      'Use the same in-game name you entered while joining. The result is matched using that name.',
      'One player is allowed to join with only one account. Playing with another account is prohibited.',
    ]),
    RuleSection('Fair play', [
      'Hacks, mod APKs, glitches, or any other unfair method are prohibited.',
      'Breaking the rules may cancel the result and can lead to an account ban.',
      'Abuse, harassment, and fighting are prohibited.',
    ]),
    RuleSection('Result', [
      'The admin will declare the result, and it will be final.',
      'If you face a problem, report it to the admin after the match with a screenshot or recording.',
      'The player is responsible for network or phone disconnections.',
    ]),
  ];

  static List<RuleSection> forMode(String label) {
    if (label.startsWith('CS ') || label.startsWith('LW ')) {
      return [
        ...(byMode[label] ?? const <RuleSection>[]),
        ...sharedSquadRules,
        ...(common),
      ];
    }
    return [...(byMode[label] ?? const <RuleSection>[]), ...common];
  }

  static const List<RuleSection> sharedSquadRules = [
    RuleSection('Match eligibility', [
      'Minimum 30 level players are allowed to participate in Ranzowin matches. Low-level players will be kicked immediately.',
      'Unregistered players are not allowed. Inviting unregistered players leads to penalties or no rewards.and you also be kicked out',
    ]),
    RuleSection('Gameplay recording', [
      'Record your gameplay. You must be asked to provide POV or recordings.',
    ]),
    RuleSection('Headshot limit', [
      'The maximum headshot percentage of every player should not be more than 80% in CS Career. Players above this limit will be kicked immediately.',
    ]),
    RuleSection('Fair play', [
      'Using hacks, griefing, teaming, or violating rules in Ranzowin matches is strictly prohibited. Violations will lead to no rewards or even an account ban.',
      'Free Fire maps must be downloaded by the player before the match starts.',
    ]),
    RuleSection('Payment', [
      'In Duo/Squad matnd password will be shared 5 minutes before the match start time.',
      'If the mches, only the captain has to pay the fees.',
    ]),
    RuleSection('Notifications', [
      'Always allow Ranzowin sound notifications on your device so you remember the match on time.',
      'Room ID aatch is late, we will send you a notification. Please confirm once on Instagram Help Support.',
      'Room ID and password will be shown in the notification and My Contest section once they are updated by the Ranzowin team.',
    ]),
    RuleSection('Match timing', [
      'The match will start at the exact time. If the time changes, we will inform you through a notification.',
    ]),
    RuleSection('Room rules', [
      'Do not share the match room ID and password with anyone. Strict action will be taken if this happens.',
      'Join the match as soon as possible. If you do not enter on time, Ranzowin cannot refund your coins.',
      'Once you join the custom room, do not keep changing your position. Otherwise, the host will kick you out.',
      'Abuse in custom room chats or anywhere on the Ranzowin platform will result in removal from the match.',
      'If you suspect cheating, capture proof and report it to Ranzowin. Ranzowin never tolerates cheating.',
    ]),
  ];
}
