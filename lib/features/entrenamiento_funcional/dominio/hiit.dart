/// Bloques HIIT: intervalos cortos de esfuerzo muy alto (RPE 8-9) alternados
/// con recuperación, todos iguales dentro del bloque.
///
/// El bloque se guarda como cualquier circuito (cada ejercicio con su trabajo
/// y su descanso), así el motor y el temporizador no cambian. Aquí viven los
/// protocolos conocidos y las cifras del HIIT.
///
/// Espejo de `src/components/Rutinas/hiit.js` del sistema web.
class ProtocoloHiit {
  final String valor;
  final String texto;
  final int trabajo;
  final int recuperacion;
  final int intervalos;
  final String nivel;
  final String ayuda;

  const ProtocoloHiit(
    this.valor,
    this.texto,
    this.trabajo,
    this.recuperacion,
    this.intervalos,
    this.nivel,
    this.ayuda,
  );
}

class Hiit {
  static const tipo = 'HIIT';
  static const personalizado = 'PERSONALIZADO';

  static const protocolos = [
    ProtocoloHiit('TABATA', 'Tabata', 20, 10, 8, 'AVANZADO',
        '20 s a tope y 10 s de pausa, 8 veces: 4 minutos muy intensos.'),
    ProtocoloHiit('40_20', '40/20', 40, 20, 10, 'AVANZADO',
        'Más trabajo que pausa (2:1). Para quien ya tolera el Tabata.'),
    ProtocoloHiit('30_30', '30/30', 30, 30, 10, 'INTERMEDIO',
        'Mismo tiempo de trabajo que de recuperación (1:1). El más versátil.'),
    ProtocoloHiit('GIBALA', 'Gibala 60/60', 60, 60, 10, 'INTERMEDIO',
        'Minutos de esfuerzo alto con un minuto de recuperación.'),
    ProtocoloHiit('LITTLE', 'Little 60/75', 60, 75, 8, 'INTERMEDIO',
        'Un minuto fuerte y algo más de recuperación (1:1,25).'),
    ProtocoloHiit('PRINCIPIANTE', 'Principiante 30/60', 30, 60, 6, 'PRINCIPIANTE',
        'El doble de recuperación que de trabajo (1:2) para empezar.'),
  ];

  /// ACTIVA (moviéndose suave) o PASIVA (quieto) entre intervalos.
  static const recuperaciones = {'ACTIVA': 'Activa', 'PASIVA': 'Pasiva'};
  static const ayudaRecuperacion = {
    'ACTIVA': 'Trote, caminata o pedaleo lento',
    'PASIVA': 'Quieto, de pie o respirando',
  };

  /// Esfuerzo objetivo del trabajo en la escala de Borg.
  static const rpe = 8;

  /// Más allá de 4 minutos el intervalo ya no es de alta intensidad.
  static const maxTrabajo = 240;

  /// Trabajo duro del día que conviene no pasar (30 min).
  static const maxTrabajoDuroDia = 1800;

  /// Grupos del catálogo que se ofrecen primero al elegir ejercicios.
  static const grupos = ['Cardio', 'Full body', 'Funcional', 'Saltos'];

  static ProtocoloHiit? protocolo(String? valor) {
    for (final p in protocolos) {
      if (p.valor == valor) return p;
    }
    return null;
  }

  /// El que corresponde al nivel de la rutina (sin nivel: 30/30).
  static ProtocoloHiit porNivel(String? nivel) => switch (nivel) {
    'PRINCIPIANTE' => protocolo('PRINCIPIANTE')!,
    'AVANZADO' => protocolo('TABATA')!,
    _ => protocolo('30_30')!,
  };

  /// Protocolo que calza con ese trabajo y recuperación, o PERSONALIZADO.
  static String calzaCon(int trabajo, int recuperacion) {
    for (final p in protocolos) {
      if (p.trabajo == trabajo && p.recuperacion == recuperacion) return p.valor;
    }
    return personalizado;
  }

  /// "2:1", "1:1", "1:2", "1:1,3"
  static String relacion(int trabajo, int recuperacion) {
    if (trabajo <= 0 || recuperacion <= 0) return '—';
    String fmt(double x) {
      final r = (x * 10).round() / 10;
      return (r == r.roundToDouble() ? r.toInt().toString() : r.toString()).replaceAll('.', ',');
    }

    return trabajo >= recuperacion
        ? '${fmt(trabajo / recuperacion)}:1'
        : '1:${fmt(recuperacion / trabajo)}';
  }

  /// Etiqueta del descanso en el temporizador.
  static String etiquetaRecuperacion(String? recuperacion) => switch (recuperacion) {
    'ACTIVA' => 'RECUPERACIÓN ACTIVA',
    'PASIVA' => 'RECUPERACIÓN PASIVA',
    _ => 'RECUPERACIÓN',
  };
}
