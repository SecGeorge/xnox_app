/// Protocolos de EMOM y AMRAP y modos de Movilidad.
///
/// Espejo de `emom.js`, `amrap.js` y `movilidad.js` del sistema web: los
/// bloques se guardan con las columnas de siempre (intervalo, tiempo límite,
/// trabajo, repeticiones...) y esto solo los arma y los explica.
class ProtocoloEmom {
  final String valor;
  final String texto;
  final int intervalo;
  final int minutos;
  final String nivel;
  final String ayuda;

  const ProtocoloEmom(this.valor, this.texto, this.intervalo, this.minutos, this.nivel, this.ayuda);
}

class ProtocoloAmrap {
  final String valor;
  final String texto;
  final int segundos;
  final String nivel;
  final String ayuda;

  const ProtocoloAmrap(this.valor, this.texto, this.segundos, this.nivel, this.ayuda);
}

class ModoMovilidad {
  final String valor;
  final String texto;
  final String cuando;
  final int? trabajo;
  final int reps;
  final bool porLado;
  final int rondas;
  final int descanso;
  final int rpe;
  final String ayuda;

  const ModoMovilidad(this.valor, this.texto, this.cuando, this.trabajo, this.reps, this.porLado, this.rondas,
      this.descanso, this.rpe, this.ayuda);
}

/// EMOM: al inicio de cada intervalo se hace la tarea y se descansa lo que
/// sobre. La tarea bien elegida ocupa entre el 30 y el 85 % del intervalo.
class Emom {
  static const protocolos = [
    ProtocoloEmom('EMOM_10', 'EMOM 10', 60, 10, 'PRINCIPIANTE',
        'Un ejercicio al inicio de cada minuto durante 10 minutos: el reloj marca el ritmo.'),
    ProtocoloEmom('EMOM_12', 'EMOM 12 alternado', 60, 12, 'INTERMEDIO', '2 a 4 ejercicios que se turnan minuto a minuto.'),
    ProtocoloEmom('EMOM_20', 'EMOM 20', 60, 20, 'AVANZADO', '20 minutos con 4 o 5 ejercicios: resistencia y ritmo sostenido.'),
    ProtocoloEmom('E2MOM_16', 'E2MOM 16', 120, 16, 'INTERMEDIO',
        'Cada 2 minutos: para trabajo pesado o largo que necesita más recuperación.'),
    ProtocoloEmom('E30S_10', 'Cada 30 s', 30, 10, 'AVANZADO', 'Intervalos de 30 s: tareas muy cortas y explosivas.'),
  ];

  static const rpe = 7;
  static const ocupacionMin = 0.3;
  static const ocupacionMax = 0.85;
  static const ocupacionIdeal = 0.6;

  static ProtocoloEmom porNivel(String? nivel) => switch (nivel) {
    'PRINCIPIANTE' => protocolos[0],
    'AVANZADO' => protocolos[2],
    _ => protocolos[1],
  };
}

/// AMRAP: la secuencia se repite todas las veces posibles dentro del tiempo.
class Amrap {
  static const protocolos = [
    ProtocoloAmrap('PRINCIPIANTE', 'Principiante 8 min', 480, 'PRINCIPIANTE',
        '2 o 3 ejercicios sencillos con pocas repeticiones, a ritmo cómodo.'),
    ProtocoloAmrap('CORTO', 'Corto 6 min', 360, 'AVANZADO', 'Pocos minutos a ritmo alto: 2 o 3 ejercicios.'),
    ProtocoloAmrap('MEDIO', 'Medio 12 min', 720, 'INTERMEDIO',
        'El más usado: 3 a 4 ejercicios a un ritmo que se pueda sostener.'),
    ProtocoloAmrap('LARGO', 'Largo 20 min', 1200, 'AVANZADO',
        'Resistencia: 4 a 5 ejercicios con ritmo constante de principio a fin.'),
  ];

  static const rpe = 7;
  static const transicionSeg = 5;
  static const maxRondasRazonable = 25;

  static ProtocoloAmrap porNivel(String? nivel) => switch (nivel) {
    'PRINCIPIANTE' => protocolos[0],
    'AVANZADO' => protocolos[3],
    _ => protocolos[2],
  };
}

/// Movilidad: dinámica antes de entrenar, estiramiento estático al final.
class Movilidad {
  static const modos = [
    ModoMovilidad('DINAMICA', 'Dinámica', 'Antes de entrenar', null, 10, true, 1, 10, 3,
        'Movimientos controlados que imitan el entrenamiento, sin sostener: 8 a 10 por lado.'),
    ModoMovilidad('ARTICULAR', 'Rotaciones articulares', 'Antes o en días de descanso', null, 5, true, 1, 5, 2,
        'Rotaciones lentas y lo más amplias posible de cada articulación: 5 por lado.'),
    ModoMovilidad('ESTATICA', 'Estiramiento estático', 'Después de entrenar', 30, 0, true, 2, 10, 2,
        'Sostener 30 s cada estiramiento, 2 veces, sin rebotes y sin dolor.'),
  ];

  static const preparacion = ['CALENTAMIENTO', 'MOVILIDAD'];
  static const minSostener = 10;
  static const maxSostener = 60;
  static const maxRpe = 4;

  static ModoMovilidad? modo(String? valor) {
    for (final m in modos) {
      if (m.valor == valor) return m;
    }
    return null;
  }
}
