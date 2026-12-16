import 'package:shared_preferences/shared_preferences.dart';

/// Claves de permiso de la app móvil. DEBEN coincidir exactamente con las
/// definidas en el panel web (src/config/modulos.js, categoría "App Móvil").
abstract class PermisosMovil {
  /// Interruptor maestro: sin este permiso el rol no puede ingresar al móvil.
  static const acceso = 'mobile_acceso';
  static const inicio = 'mobile_inicio';
  static const miembros = 'mobile_miembros';
  static const miembrosGestion = 'mobile_miembros_gestion';

  /// Registrar la entrada de los socios desde el móvil. Todavía no existe en
  /// el panel web: hasta que se agregue allí, solo lo tiene el Administrador.
  static const asistencia = 'mobile_asistencia';
  static const pagos = 'mobile_pagos';
  static const pagosRegistrar = 'mobile_pagos_registrar';

  /// Punto de venta: vender productos de la tienda desde el móvil.
  static const ventas = 'mobile_ventas';

  /// Bandeja de pedidos que los clientes hacen desde la app (cobrar, entregar
  /// canjes y cancelar).
  static const pedidos = 'mobile_pedidos';

  /// Historial de ventas ya registradas (montos cobrados del negocio).
  static const ventasHistorial = 'mobile_ventas_historial';

  static const publicidad = 'mobile_publicidad';
  static const publicidadGestion = 'mobile_publicidad_gestion';
  static const marketing = 'mobile_marketing';
  static const rutinas = 'mobile_rutinas';
  static const rutinasGestion = 'mobile_rutinas_gestion';

  /// Ver lo que comen los socios; con `gestion`, asignar plan, metas y altura.
  static const nutricion = 'mobile_nutricion';
  static const nutricionGestion = 'mobile_nutricion_gestion';
  static const lectorPagos = 'mobile_lector_pagos';
  static const notifEnviar = 'mobile_notif_enviar';
  static const ajustesNegocio = 'mobile_ajustes_negocio';
  static const ajustesYape = 'mobile_ajustes_yape';

  /// Leer el buzón de recomendaciones. DEJAR una recomendación no requiere
  /// permiso: está abierto a cualquier perfil de la app.
  static const recomendaciones = 'mobile_recomendaciones';

  /// Abrir un turno de caja. Es la clave del módulo Caja del panel web, no
  /// una propia del móvil; los roles antiguos la tienen como `caja` o
  /// `ventas` (sus `legacy` en modulos.js).
  static const cajaApertura = 'caja_apertura';

  /// Publicar en Facebook e Instagram. Clave del módulo Redes sociales del
  /// panel web (Marketing), la misma que muestra «Compartir» en su Publicidad.
  static const redesSociales = 'redes_sociales';
  static const cajaAperturaLegado = ['caja_apertura', 'caja', 'ventas'];
}

/// Permisos especiales del panel web (Roles › Permisos especiales) que también
/// valen para la app. Igual que en el web (`tienePermiso` de modulos.js) se
/// miran en el CSV del rol, SIN el pase libre del Administrador: usar
/// [Permisos.enRol], no [Permisos.tiene].
abstract class PermisosEspeciales {
  /// Editar el monto total al cobrar una membresía (el Administrador siempre puede).
  static const editarMontoTotal = 'editar_monto_total';

  /// Cobrar o registrar con la caja cerrada.
  static const cobrarSinCaja = 'cobrar_sin_caja';

  /// Pedir el N° de operación en los cobros que no son en efectivo.
  static const numeroOperacion = 'numero_operacion';

  /// Cambiar el asesor que el CRM atribuye a una venta.
  static const cambiarAsesorVenta = 'cambiar_asesor_venta';
}

/// Permisos del usuario en sesión, usados para mostrar/ocultar secciones y
/// acciones en la app móvil. Llegan del backend como CSV en el login (ej.
/// "mobile_inicio,mobile_pagos") y se guardan en SharedPreferences.
///
/// El rol Administrador (id_rol 1) tiene acceso total: `tiene()` siempre es
/// verdadero para él, sin importar el CSV.
class Permisos {
  final Set<String> _claves;
  final int idRol;

  const Permisos._(this._claves, this.idRol);

  /// Carga los permisos y el rol guardados durante el login.
  static Future<Permisos> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    return Permisos.desde(
      prefs.getString('permisos') ?? '',
      int.tryParse(prefs.getString('idRol') ?? '') ?? 0,
    );
  }

  /// Construye desde un CSV de permisos y un id de rol (útil para pruebas).
  factory Permisos.desde(String csv, int idRol) {
    final claves = csv
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toSet();
    return Permisos._(claves, idRol);
  }

  /// El Administrador (rol 1) puede ver y hacer todo en el móvil.
  bool get esAdministrador => idRol == 1;

  /// ¿El usuario tiene la clave de permiso indicada?
  bool tiene(String clave) => esAdministrador || _claves.contains(clave);

  /// ¿El CSV del rol trae la clave? Sin pase libre del Administrador: es como
  /// el panel web evalúa los permisos especiales ([PermisosEspeciales]).
  bool enRol(String clave) => _claves.contains(clave);

  /// ¿Tiene al menos una de las claves indicadas?
  bool tieneAlguno(Iterable<String> claves) =>
      esAdministrador || claves.any(_claves.contains);
}
