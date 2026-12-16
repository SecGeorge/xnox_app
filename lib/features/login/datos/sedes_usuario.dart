import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/features/login/dominio/entidades/sucursal.dart';

/// Sedes a las que tiene acceso el usuario del personal y cuál está activa.
///
/// El login guarda la lista (viene de `obtener_empresas`/`obtener_sucursales`)
/// y toda la app trabaja con la sede activa en `idSucursal`.
class SedesUsuario {
  static const _claveLista = 'sucursalesUsuario';
  static const _claveNombre = 'nombreSucursal';

  /// Guarda la lista de sedes del usuario.
  static Future<void> guardarLista(List<Sucursal> sedes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _claveLista,
      jsonEncode([
        for (final s in sedes) {'id': s.id, 'nombre': s.nombre},
      ]),
    );
  }

  static Future<List<Sucursal>> lista() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final datos = jsonDecode(prefs.getString(_claveLista) ?? '[]');
      if (datos is! List) return [];
      return datos
          .whereType<Map>()
          .map((e) => Sucursal.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => s.id > 0)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Sede activa, o null si no hay lista guardada.
  static Future<Sucursal?> activa() async {
    final prefs = await SharedPreferences.getInstance();
    final id = int.tryParse(prefs.getString('idSucursal') ?? '');
    for (final s in await lista()) {
      if (s.id == id) return s;
    }
    final nombre = prefs.getString(_claveNombre);
    if (id == null || nombre == null) return null;
    return Sucursal(id: id, nombre: nombre);
  }

  /// Cambia la sede con la que trabaja la app.
  static Future<void> activar(Sucursal sede) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('idSucursal', sede.id.toString());
    await prefs.setString(_claveNombre, sede.nombre);
  }
}
