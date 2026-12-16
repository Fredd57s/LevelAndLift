import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/features/rpg_engine/domain/player_stats.dart';
void main() {
  test('El perfil conserva las estadísticas del servidor', () {
    final stats = PlayerStats.fromJson('athlete-42', {'level': 4, 'xp': 350, 'hp': 85});
    expect(stats.id, 'athlete-42');
    expect(stats.level, 4);
    expect(stats.xp, 350);
    expect(stats.hp, 85);
  });
}
