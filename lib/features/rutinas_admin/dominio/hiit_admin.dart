import 'package:xnox_app/features/entrenamiento_funcional/dominio/hiit.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/motor_rutina.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/rutina_admin.dart';

/// Intervalo único de un bloque HIIT: el del primer ejercicio. [uniforme] dice
/// si todos tienen el mismo (los HIIT viejos podían tener tiempos distintos).
typedef IntervaloHiit = ({int trabajo, int recuperacion, int? rpe, bool uniforme});

/// Lo propio del bloque HIIT en el editor. Espejo de `hiit.js` del web.
extension HiitDia on DiaAdmin {
  bool get esHiit => tipo == Hiit.tipo;

  /// Los ejercicios con nombre; mientras no haya ninguno, las filas que se
  /// están llenando.
  List<EjercicioAdmin> get _filas {
    final con = ejercicios.where((e) => e.nombre.trim().isNotEmpty).toList();
    return con.isNotEmpty ? con : ejercicios;
  }

  IntervaloHiit get intervaloHiit {
    final ejs = _filas;
    final primero = ejs.isEmpty ? null : ejs.first;
    final trabajo = primero?.trabajoSeg ?? 0;
    final recuperacion = (primero?.descansoSeg ?? 0) > 0 ? primero!.descansoSeg! : (descansoRondaSeg ?? 0);
    final uniforme = ejs.every(
      (e) => (e.trabajoSeg ?? 0) == trabajo && ((e.descansoSeg ?? 0) > 0 ? e.descansoSeg! : recuperacion) == recuperacion,
    );
    return (trabajo: trabajo, recuperacion: recuperacion, rpe: primero?.rpe, uniforme: uniforme);
  }

  String get protocoloHiit => Hiit.calzaCon(intervaloHiit.trabajo, intervaloHiit.recuperacion);

  /// Todos los ejercicios con el mismo trabajo y recuperación (también entre
  /// vueltas).
  void aplicarIntervalo(int? trabajo, int? recuperacion) {
    for (final e in ejercicios) {
      e.trabajoSeg = (trabajo ?? 0) > 0 ? trabajo : null;
      e.descansoSeg = (recuperacion ?? 0) > 0 ? recuperacion : null;
    }
    descansoRondaSeg = (recuperacion ?? 0) > 0 ? recuperacion : null;
  }

  void aplicarRpe(int? rpe) {
    for (final e in ejercicios) {
      e.rpe = rpe;
    }
  }

  int vueltasPara(int intervalos) {
    final n = _filas.isEmpty ? 1 : _filas.length;
    final v = (intervalos / n).round();
    return v < 1 ? 1 : v;
  }

  void aplicarProtocolo(ProtocoloHiit p) {
    aplicarIntervalo(p.trabajo, p.recuperacion);
    rondas = vueltasPara(p.intervalos);
  }

  int get intervalosHiit => _filas.length * (rondas < 1 ? 1 : rondas);

  int get trabajoDuroHiit => intervalosHiit * intervaloHiit.trabajo;

  /// Consejos que no bloquean el guardado.
  List<String> avisosHiit(List<DiaAdmin> delDia, String? nivel) {
    final i = intervaloHiit;
    final duroDia = delDia.where((b) => b.esHiit).fold<int>(0, (s, b) => s + b.trabajoDuroHiit);
    return [
      if (!i.uniforme) 'Los ejercicios tienen tiempos distintos: al cambiar el intervalo se igualan todos.',
      if (i.trabajo > Hiit.maxTrabajo)
        'Un intervalo de más de 4 minutos ya no es de alta intensidad: acórtalo o usa un circuito.',
      if (nivel == 'PRINCIPIANTE' && i.trabajo > 0 && i.recuperacion < i.trabajo)
        'Para principiantes conviene recuperar al menos lo mismo que se trabaja (1:1 o 1:2).',
      if (duroDia > Hiit.maxTrabajoDuroDia)
        'El trabajo duro del día suma ${formatoDuracion(duroDia)}; en HIIT conviene no pasar de 30 min.',
    ];
  }

  /// Hay un calentamiento antes de este bloque en su día.
  bool tieneCalentamiento(List<DiaAdmin> delDia) {
    final i = delDia.indexOf(this);
    return delDia.take(i == -1 ? delDia.length : i).any((b) => b.tipo == 'CALENTAMIENTO');
  }
}

EjercicioAdmin _preparacion(String nombre, int trabajo, int rpe, {bool porLado = false, int? descanso}) =>
    EjercicioAdmin(nombre: nombre, trabajoSeg: trabajo, rpe: rpe, porLado: porLado, descansoSeg: descanso);

/// Calentamiento de unos 6 minutos que sube el pulso de a pocos.
DiaAdmin calentamientoHiit(String dia) => DiaAdmin(
  diaSemana: dia,
  tipo: 'CALENTAMIENTO',
  nombre: 'Calentamiento',
  ejercicios: [
    _preparacion('Trote suave', 180, 3),
    _preparacion('Movilidad articular', 120, 2),
    _preparacion('Jumping jacks', 60, 4),
  ],
);

/// Vuelta a la calma de unos 4 minutos: estiramientos sostenidos 30 s por lado.
DiaAdmin vueltaCalmaHiit(String dia) => DiaAdmin(
  diaSemana: dia,
  tipo: 'MOVILIDAD',
  nombre: 'Vuelta a la calma',
  ejercicios: [
    _preparacion('Estiramiento de cuádriceps', 30, 2, porLado: true, descanso: 10),
    _preparacion('Estiramiento de isquiotibiales', 30, 2, porLado: true, descanso: 10),
    _preparacion('Estiramiento de pecho y hombros', 30, 2, porLado: true, descanso: 10),
  ],
);
