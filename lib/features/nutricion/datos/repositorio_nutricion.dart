import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';

/// Error de nutrición con un mensaje listo para mostrar.
class ErrorNutricion implements Exception {
  final String mensaje;
  const ErrorNutricion(this.mensaje);

  @override
  String toString() => mensaje;
}

/// Habla con `nutricion.php`. No guarda nada en el teléfono: buscar
/// alimentos ya necesita internet (catálogo del gimnasio + Open Food Facts),
/// así que todo va directo al servidor. Cada comida lleva un `uid` propio para
/// que un reintento no la duplique.
///
/// El socio usa los métodos sin [miembroId] (el backend lo toma de su
/// sesión); el personal pasa el socio que está viendo.
class RepositorioNutricion {
  static const _ruta = 'nutricion.php';
  final _http = HttpService();
  final _azar = Random.secure();

  String nuevoUid() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_azar.nextInt(1 << 32)}';

  Future<Map<String, dynamic>> _pedir(Map<String, dynamic> datos) async {
    var resp = await _http.obtenerConDatos(datos, _ruta);
    if (resp is String) {
      try {
        resp = jsonDecode(resp);
      } catch (_) {}
    }
    if (resp is! Map) {
      throw const ErrorNutricion('No se pudo conectar con el gimnasio');
    }
    final mapa = Map<String, dynamic>.from(resp);
    if (mapa['error'] != null && mapa['resultado'] == null) {
      throw ErrorNutricion('${mapa['error']}');
    }
    return mapa;
  }

  /// Para guardar: falla con el mensaje del servidor si no se pudo.
  Future<void> _guardar(Map<String, dynamic> datos) async {
    final r = await _pedir(datos);
    if (r['resultado'] != true) {
      throw ErrorNutricion(
        '${r['mensaje'] ?? r['error'] ?? 'No se pudo guardar'}',
      );
    }
  }

  /// Perfil, metas, plan, comidas y días entre [desde] y [hasta]. Con
  /// [conDias] (personal) el plan trae sus días, horarios y nombres, y
  /// llegan los controles del socio.
  Future<ResumenNutricion> resumen({
    int? miembroId,
    required DateTime desde,
    required DateTime hasta,
    bool conDias = false,
  }) async {
    final r = await _pedir({
      'metodo': miembroId == null ? 'mi_resumen' : 'detalle',
      'miembro_id': ?miembroId,
      if (conDias) 'con_dias': true,
      'desde': isoFecha(desde),
      'hasta': isoFecha(hasta),
    });
    if (r['resultado'] != true) {
      throw ErrorNutricion('${r['error'] ?? 'No se pudo cargar tu nutrición'}');
    }
    return ResumenNutricion.desdeJson(r);
  }

  /// Catálogo del gimnasio y, si hay pocos, Open Food Facts. Un número de 8 a
  /// 14 dígitos se busca como código de barras.
  Future<List<Alimento>> buscar(String texto) async {
    final r = await _pedir({'metodo': 'buscar_alimento', 'texto': texto});
    return [
      for (final a in (r['datos'] as List?) ?? const [])
        Alimento.desdeJson(Map<String, dynamic>.from(a)),
    ];
  }

  Future<Alimento?> porCodigo(String codigo) async {
    final r = await _pedir({'metodo': 'alimento_codigo', 'codigo': codigo});
    return r['alimento'] is Map
        ? Alimento.desdeJson(Map<String, dynamic>.from(r['alimento']))
        : null;
  }

  /// Comida casera o producto que no está en la búsqueda (valores por 100 g).
  Future<Alimento> crearAlimento({
    required String nombre,
    required double porcionG,
    String? porcionNombre,
    required Map<String, double?> por100g,
  }) async {
    final r = await _pedir({
      'metodo': 'crear_alimento',
      'alimento': {
        'nombre': nombre,
        'porcion_g': porcionG,
        'porcion_nombre': porcionNombre ?? '',
        'por_100g': por100g,
      },
    });
    if (r['resultado'] != true || r['alimento'] is! Map) {
      throw ErrorNutricion('${r['mensaje'] ?? 'No se pudo crear el alimento'}');
    }
    return Alimento.desdeJson(Map<String, dynamic>.from(r['alimento']));
  }

  Future<void> guardarPerfil({
    int? miembroId,
    required double alturaCm,
    String? sexo,
    required String objetivo,
    required int actividad,
  }) => _guardar({
    'metodo': miembroId == null ? 'guardar_perfil' : 'guardar_perfil_socio',
    'miembro_id': ?miembroId,
    'perfil': {
      'altura_cm': alturaCm,
      'sexo': sexo ?? '',
      'objetivo': objetivo,
      'actividad': actividad,
    },
  });

  // ---- Socio ---------------------------------------------------------------

  Future<void> guardarConsumo({
    String? uid,
    required DateTime fecha,
    required String tiempo,
    required int alimentoId,
    required double cantidadG,
    int? planItemId,
  }) => _guardar({
    'metodo': 'guardar_consumo',
    'consumo': {
      'uid': uid ?? nuevoUid(),
      'fecha': isoFecha(fecha),
      'tiempo': tiempo,
      'alimento_id': alimentoId,
      'cantidad_g': cantidadG,
      'plan_item_id': ?planItemId,
    },
  });

  Future<void> eliminarConsumo(String uid) =>
      _guardar({'metodo': 'eliminar_consumo', 'uid': uid});

  // ---- Personal ------------------------------------------------------------

  Future<int> _sucursal() async {
    final prefs = await SharedPreferences.getInstance();
    return int.tryParse(prefs.getString('idSucursal') ?? '') ?? 0;
  }

  /// Plan completo del socio (por día, horarios, nombres y metas). Siempre
  /// con `con_dias`: sin él, el backend rechaza los planes por día.
  Future<void> guardarPlan(int miembroId, PlanEditable plan) => _guardar({
    'metodo': 'guardar_plan',
    'con_dias': true,
    'miembro_id': miembroId,
    'plan': plan.aPayload(),
  });

  /// Socios de la sede que usan nutrición (pestaña Clientes).
  Future<List<SocioNutricion>> socios() async {
    final r = await _pedir({
      'metodo': 'socios',
      'sucursal_id': await _sucursal(),
    });
    return [
      for (final s in (r['datos'] as List?) ?? const [])
        SocioNutricion.desdeJson(Map<String, dynamic>.from(s)),
    ];
  }

  Future<List<SocioBusqueda>> buscarSocios(String texto) async {
    final r = await _pedir({
      'metodo': 'buscar_miembros',
      'texto': texto,
      'sucursal_id': await _sucursal(),
    });
    return [
      for (final s in (r['datos'] as List?) ?? const [])
        SocioBusqueda.desdeJson(Map<String, dynamic>.from(s)),
    ];
  }

  Future<List<PlanGeneralResumen>> planesGenerales() async {
    final r = await _pedir({
      'metodo': 'planes_generales',
      'sucursal_id': await _sucursal(),
    });
    return [
      for (final p in (r['datos'] as List?) ?? const [])
        PlanGeneralResumen.desdeJson(Map<String, dynamic>.from(p)),
    ];
  }

  Future<PlanNutricion> planGeneral(int planId) async {
    final r = await _pedir({
      'metodo': 'plan_general',
      'plan_id': planId,
      'sucursal_id': await _sucursal(),
    });
    if (r['resultado'] != true || r['plan'] is! Map) {
      throw ErrorNutricion('${r['error'] ?? 'No se encontró el plan general'}');
    }
    return PlanNutricion.desdeJson(Map<String, dynamic>.from(r['plan']));
  }

  /// Crea ([planId] 0) o edita un plan general; devuelve su id.
  Future<int> guardarPlanGeneral(int planId, PlanEditable plan) async {
    final r = await _pedir({
      'metodo': 'guardar_plan_general',
      'plan_id': planId,
      'sucursal_id': await _sucursal(),
      'plan': plan.aPayload(conFechaInicio: false),
    });
    if (r['resultado'] != true) {
      throw ErrorNutricion(
        '${r['mensaje'] ?? r['error'] ?? 'No se pudo guardar'}',
      );
    }
    return int.tryParse('${r['id']}') ?? planId;
  }

  Future<void> eliminarPlanGeneral(int planId) async => _guardar({
    'metodo': 'eliminar_plan_general',
    'plan_id': planId,
    'sucursal_id': await _sucursal(),
  });

  /// Copia el plan general a los socios; devuelve el mensaje del servidor.
  Future<String> asignarPlanGeneral(int planId, List<int> miembros) async {
    final r = await _pedir({
      'metodo': 'asignar_plan_general',
      'plan_id': planId,
      'miembros': miembros,
      'sucursal_id': await _sucursal(),
    });
    if (r['resultado'] != true) {
      throw ErrorNutricion(
        '${r['mensaje'] ?? r['error'] ?? 'No se pudo asignar'}',
      );
    }
    return '${r['mensaje'] ?? 'Plan asignado'}';
  }

  /// Arma una dieta con el catálogo según objetivo, perfil y preferencias.
  Future<DietaGenerada> generarPlan({
    required String objetivo,
    required Map<String, dynamic> perfil,
    required Map<String, bool> preferencias,
    double? kcalObjetivo,
  }) async {
    final r = await _pedir({
      'metodo': 'generar_plan',
      'datos': {
        'objetivo': objetivo,
        'perfil': perfil,
        'kcal_objetivo': kcalObjetivo,
        'preferencias': preferencias,
      },
    });
    if (r['resultado'] != true) {
      throw ErrorNutricion(
        '${r['mensaje'] ?? r['error'] ?? 'No se pudo generar la dieta'}',
      );
    }
    return DietaGenerada.desdeJson(r);
  }

  /// Peso objetivo y próxima evaluación (null los borra).
  Future<void> guardarSeguimiento(
    int miembroId, {
    double? pesoObjetivo,
    String? proximaEvaluacion,
  }) => _guardar({
    'metodo': 'guardar_seguimiento',
    'miembro_id': miembroId,
    'seguimiento': {
      'peso_objetivo': pesoObjetivo,
      'proxima_evaluacion': proximaEvaluacion,
    },
  });

  Future<void> guardarEvaluacion(
    int miembroId, {
    required String fecha,
    double? peso,
    double? grasaPct,
    double? masaMuscularKg,
    double? cinturaCm,
    String? observacion,
  }) => _guardar({
    'metodo': 'guardar_evaluacion',
    'miembro_id': miembroId,
    'evaluacion': {
      'fecha': fecha,
      'peso': peso,
      'grasa_pct': grasaPct,
      'masa_muscular_kg': masaMuscularKg,
      'cintura_cm': cinturaCm,
      'observacion': observacion ?? '',
    },
  });

  Future<void> eliminarEvaluacion(int miembroId, int id) => _guardar({
    'metodo': 'eliminar_evaluacion',
    'miembro_id': miembroId,
    'id': id,
  });

  Future<void> eliminarPlan(int miembroId) =>
      _guardar({'metodo': 'eliminar_plan', 'miembro_id': miembroId});

  Future<void> guardarMetas(int miembroId, List<MetaNutricion> metas) =>
      _guardar({
        'metodo': 'guardar_metas',
        'miembro_id': miembroId,
        'metas': [for (final m in metas) m.aJson()],
      });

  Future<void> restablecerMetas(int miembroId) =>
      _guardar({'metodo': 'restablecer_metas', 'miembro_id': miembroId});
}
