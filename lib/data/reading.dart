/// Un relevé du compteur Linky : les deux index cumulés (en kWh) lus sur
/// l'écran du compteur à un instant donné.
class Reading {
  final int? id;
  final DateTime at;

  /// Index cumulé heures creuses (kWh), tel qu'affiché par le Linky.
  final double hc;

  /// Index cumulé heures pleines (kWh), tel qu'affiché par le Linky.
  final double hp;

  final String? note;

  const Reading({
    this.id,
    required this.at,
    required this.hc,
    required this.hp,
    this.note,
  });

  double get total => hc + hp;

  Reading copyWith({int? id, DateTime? at, double? hc, double? hp, String? note}) =>
      Reading(
        id: id ?? this.id,
        at: at ?? this.at,
        hc: hc ?? this.hc,
        hp: hp ?? this.hp,
        note: note ?? this.note,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'at': at.millisecondsSinceEpoch,
        'hc': hc,
        'hp': hp,
        'note': note,
      };

  factory Reading.fromMap(Map<String, Object?> m) => Reading(
        id: m['id'] as int?,
        at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        hc: (m['hc'] as num).toDouble(),
        hp: (m['hp'] as num).toDouble(),
        note: m['note'] as String?,
      );
}
