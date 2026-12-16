import 'package:xnox_app/features/entrenamiento_funcional/dominio/formatos.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/motor_rutina.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/rutina_admin.dart';

/// Trabajo y descanso estimados de una tarea EMOM dentro de su intervalo.
typedef EstimacionEmom = ({int trabajo, int descanso, String estado});

/// Segundos que toma la tarea (0 si no hay cómo estimarla).
int trabajoTarea(EjercicioAdmin e) {
  final lados = e.porLado ? 2 : 1;
  if ((e.trabajoSeg ?? 0) > 0) return lados * e.trabajoSeg!;
  if (e.repeticiones > 0) return lados * e.repeticiones * MotorRutina.segundosPorRep(e.plan);
  return 0;
}

/// Lo propio de EMOM, AMRAP y Movilidad en el editor. Espejo de emom.js,
/// amrap.js y movilidad.js del web.
extension FormatosDia on DiaAdmin {
  List<EjercicioAdmin> get _conNombre => ejercicios.where((e) => e.nombre.trim().isNotEmpty).toList();
  List<EjercicioAdmin> get _filas => _conNombre.isNotEmpty ? _conNombre : ejercicios;

  // ------------------------------------------------------------------ EMOM
  int get intervaloEmom => (intervaloSeg ?? 0) > 0 ? intervaloSeg! : MotorRutina.intervaloEmomDefecto;

  String? get protocoloEmom {
    for (final p in Emom.protocolos) {
      if (p.intervalo == intervaloEmom && p.minutos * 60 == (tiempoLimiteSeg ?? 0)) return p.valor;
    }
    return null;
  }

  void aplicarProtocoloEmom(ProtocoloEmom p) {
    intervaloSeg = p.intervalo;
    tiempoLimiteSeg = p.minutos * 60;
  }

  int get intervalosEmom => (tiempoLimiteSeg ?? 0) > 0
      ? tiempoLimiteSeg! ~/ intervaloEmom
      : (rondas < 1 ? 1 : rondas) * _filas.length;

  EstimacionEmom estimacionEmom(EjercicioAdmin e) {
    final trabajo = trabajoTarea(e);
    final intervalo = intervaloEmom;
    final estado = trabajo == 0
        ? 'sin_dato'
        : trabajo >= intervalo * Emom.ocupacionMax
        ? 'sin_descanso'
        : trabajo < intervalo * Emom.ocupacionMin
        ? 'corto'
        : 'ok';
    return (trabajo: trabajo, descanso: trabajo >= intervalo ? 0 : intervalo - trabajo, estado: estado);
  }

  /// Repeticiones para ocupar ~60 % del intervalo con el ritmo del ejercicio.
  int repsSugeridasEmom(EjercicioAdmin e) {
    final porRep = MotorRutina.segundosPorRep(e.plan) * (e.porLado ? 2 : 1);
    final r = (intervaloEmom * Emom.ocupacionIdeal) ~/ porRep;
    return r < 1 ? 1 : r;
  }

  /// Tiempo total más cercano en que todos los ejercicios se repiten igual.
  int? get tiempoParejoEmom {
    final n = _filas.length;
    final intervalos = intervalosEmom;
    if (n < 2 || intervalos % n == 0) return null;
    return ((intervalos + n - 1) ~/ n) * n * intervaloEmom;
  }

  List<String> get avisosEmom {
    final parejo = tiempoParejoEmom;
    return [
      for (final e in _conNombre)
        if (estimacionEmom(e).estado == 'sin_descanso')
          '${e.nombre}: casi no queda descanso dentro del intervalo; prueba con ${repsSugeridasEmom(e)} repeticiones.',
      if (parejo != null)
        'Con ${_filas.length} ejercicios no todos se repiten igual: usa ${formatoDuracion(parejo)} en total.',
      if (intervalosEmom * intervaloEmom > 1800) 'Más de 30 minutos de EMOM cuesta sostenerlo: divídelo en dos bloques.',
    ];
  }

  // ----------------------------------------------------------------- AMRAP
  String? get protocoloAmrap {
    for (final p in Amrap.protocolos) {
      if (p.segundos == (tiempoLimiteSeg ?? 0)) return p.valor;
    }
    return null;
  }

  void aplicarProtocoloAmrap(ProtocoloAmrap p) => tiempoLimiteSeg = p.segundos;

  /// Segundos estimados de una ronda: cada tarea más el cambio al siguiente.
  int get rondaAmrap {
    final trabajo = _conNombre.fold<int>(0, (s, e) => s + trabajoTarea(e));
    return trabajo == 0 ? 0 : trabajo + _conNombre.length * Amrap.transicionSeg;
  }

  int get rondasAmrap => rondaAmrap == 0 ? 0 : (tiempoLimiteSeg ?? 0) ~/ rondaAmrap;

  List<String> get avisosAmrap {
    final tiempo = tiempoLimiteSeg ?? 0;
    final n = _conNombre.length;
    return [
      if (rondaAmrap > 0 && tiempo > 0 && rondaAmrap > tiempo)
        'No alcanza para una ronda completa: baja repeticiones o sube el tiempo.'
      else if (rondasAmrap > Amrap.maxRondasRazonable)
        'Cada ronda dura unos ${formatoDuracion(rondaAmrap)} (≈ $rondasAmrap rondas): sube repeticiones o agrega ejercicios.',
      if (n == 1) 'Un AMRAP suele combinar de 2 a 5 ejercicios.',
      if (n > 6) 'Con más de 6 ejercicios la ronda se hace larga y cuesta llevar la cuenta.',
      if (tiempo > 1800) 'Más de 30 minutos de AMRAP cuesta sostenerlo: divídelo en varios bloques.',
    ];
  }

  // -------------------------------------------------------------- Movilidad
  /// Modo que calza con los ejercicios, o null si los mezclan.
  String? get modoMovilidad {
    final ejs = _filas;
    if (ejs.isEmpty) return null;
    if (ejs.every((e) => (e.trabajoSeg ?? 0) > 0 && e.repeticiones <= 0)) return 'ESTATICA';
    if (ejs.every((e) => e.repeticiones > 0 && (e.trabajoSeg ?? 0) <= 0)) {
      return ejs.every((e) => e.repeticiones <= 5) ? 'ARTICULAR' : 'DINAMICA';
    }
    return null;
  }

  void aplicarModoMovilidad(ModoMovilidad m) {
    rondas = m.rondas;
    descansoRondaSeg = m.descanso;
    for (final e in ejercicios) {
      e
        ..trabajoSeg = m.trabajo
        ..repeticiones = m.reps
        ..descansoSeg = m.descanso
        ..porLado = m.porLado
        ..rpe = m.rpe;
    }
  }

  bool get _esEntrenamiento => !Movilidad.preparacion.contains(tipo);

  /// Al agregarlo: estático si ya hay entrenamiento antes en el día; si no, dinámico.
  ModoMovilidad modoSegunPosicion(List<DiaAdmin> delDia) {
    final i = delDia.indexOf(this);
    final antes = delDia.take(i < 0 ? 0 : i);
    return Movilidad.modo(antes.any((b) => b._esEntrenamiento) ? 'ESTATICA' : 'DINAMICA')!;
  }

  List<String> avisosMovilidad(List<DiaAdmin> delDia) {
    final modo = modoMovilidad;
    final i = delDia.indexOf(this);
    final despues = i < 0 ? <DiaAdmin>[] : delDia.sublist(i + 1);
    final antes = i < 0 ? <DiaAdmin>[] : delDia.sublist(0, i);
    return [
      if (modo == 'ESTATICA' && despues.any((b) => b._esEntrenamiento))
        'El estiramiento estático antes de entrenar puede restar fuerza y potencia: déjalo para el final o usa movilidad dinámica.',
      if ((modo == 'DINAMICA' || modo == 'ARTICULAR') && antes.any((b) => b._esEntrenamiento) && despues.isEmpty)
        'Al terminar el entrenamiento conviene estiramiento estático para volver a la calma.',
      for (final e in _conNombre)
        if ((e.trabajoSeg ?? 0) > Movilidad.maxSostener)
          '${e.nombre}: más de 60 s sosteniendo no suma; 30 s es suficiente.'
        else if ((e.trabajoSeg ?? 0) > 0 && e.trabajoSeg! < Movilidad.minSostener)
          '${e.nombre}: sostén al menos 10 s.',
      if (_conNombre.any((e) => (e.rpe ?? 0) > Movilidad.maxRpe)) 'La movilidad va suave (RPE 2 a 4): tensión sin dolor.',
    ];
  }
}
