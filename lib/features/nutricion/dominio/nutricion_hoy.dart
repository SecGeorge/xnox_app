import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';

/// La comida que le toca ahora al socio, según el plan de su entrenador.
class ComidaQueToca {
  final TiempoComida tiempo;

  /// El que le puso el entrenador ("Avena con plátano"), o null.
  final String? nombrePropio;

  /// 'HH:mm', o vacío si esa comida no tiene hora.
  final String hora;
  final List<ItemPlan> pendientes;

  const ComidaQueToca({
    required this.tiempo,
    this.nombrePropio,
    required this.hora,
    required this.pendientes,
  });

  /// "Almuerzo" o "Desayuno: avena con plátano".
  String get nombre => nombrePropio == null
      ? tiempo.nombre
      : '${tiempo.nombre}: $nombrePropio';

  Map<String, double> get aporte =>
      sumarAportes(pendientes.map((i) => i.aporte));
}

/// Lo de hoy en pocas cifras: qué toca comer y cuánto lleva.
class NutricionHoy {
  final ResumenNutricion resumen;
  final DateTime ahora;

  NutricionHoy(this.resumen, this.ahora);

  /// Cuánto se espera una comida después de su hora antes de pasar a la
  /// siguiente.
  static const _margenMinutos = 150;

  late final List<Consumo> _comido = resumen.consumosDe(isoFecha(ahora));

  late final Map<String, double> totales = sumarAportes(
    _comido.map((c) => c.aporte),
  );

  bool get tienePlan => resumen.plan?.items.isNotEmpty ?? false;

  /// Ya registró algo de cada comida del plan.
  bool get planCompleto => tienePlan && _pendientes.isEmpty;

  String get objetivo =>
      PerfilNutricion.objetivos[resumen.perfil.objetivo] ??
      PerfilNutricion.objetivos['mantener']!;

  /// Sin altura o peso no hay metas que mostrar.
  bool get tieneMetas => (resumen.meta('kcal')?.cantidad ?? 0) > 0;

  /// Comidas del plan sin terminar, en orden del día. Si en una comió otra
  /// cosa (sin marcar el plan), cuenta como hecha.
  late final List<ComidaQueToca> _pendientes = () {
    final plan = resumen.plan;
    if (plan == null) return const <ComidaQueToca>[];
    final config = ConfigPlan.desdeJson(plan.config);
    final hechos = {for (final c in _comido) ?c.planItemId};
    final otraCosa = {
      for (final c in _comido)
        if (c.planItemId == null) c.tiempo,
    };
    final dia = ahora.weekday;
    final lista = <ComidaQueToca>[];
    for (final t in TiempoComida.plan) {
      if (otraCosa.contains(t.clave)) continue;
      final faltan = [
        for (final i in plan.de(t.clave))
          if ((i.dia == null || i.dia == dia) && !hechos.contains(i.id)) i,
      ];
      if (faltan.isEmpty) continue;
      lista.add(
        ComidaQueToca(
          tiempo: t,
          // Se guardan como 'dia|comida'; 0 = todos los días.
          nombrePropio:
              config.nombres['$dia|${t.clave}'] ??
              config.nombres['0|${t.clave}'],
          hora: config.horarios[t.clave] ?? t.hora,
          pendientes: faltan,
        ),
      );
    }
    // Por hora; las que no tienen, al final.
    lista.sort(
      (a, b) => (_minutos(a.hora) ?? 9999).compareTo(_minutos(b.hora) ?? 9999),
    );
    return lista;
  }();

  /// La primera pendiente cuya hora no pasó hace mucho. De noche, cuando ya
  /// pasaron todas, la última que quedó.
  ComidaQueToca? get toca {
    if (_pendientes.isEmpty) return null;
    final minuto = ahora.hour * 60 + ahora.minute;
    for (final c in _pendientes) {
      final hora = _minutos(c.hora);
      if (hora == null || minuto <= hora + _margenMinutos) return c;
    }
    return _pendientes.last;
  }

  static int? _minutos(String hora) {
    final p = hora.split(':');
    if (p.length < 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return h == null || m == null ? null : h * 60 + m;
  }
}
