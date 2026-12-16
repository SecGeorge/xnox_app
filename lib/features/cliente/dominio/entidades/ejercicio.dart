import 'package:xnox_app/features/cliente/dominio/entidades/marca.dart';

/// Un ejercicio dentro de un día de una rutina, con su historial de marcas (PR).
class Ejercicio {
  final int id;
  final String nombre;
  final int series;
  final int repeticiones;
  final String? observaciones;
  final List<Marca> marcas;

  /// Id del ejercicio en el catálogo del gimnasio, si se eligió de ahí.
  /// Null cuando el nombre se escribió a mano y no se pudo catalogar.
  final int? catalogoId;

  /// URL absoluta de la imagen de referencia (la portada del catálogo).
  final String? imagenUrl;

  /// URL absoluta del video de ejecución que subió el gimnasio, si lo tiene.
  final String? videoUrl;

  /// Descanso entre series que fijó el gimnasio desde el web (segundos), o
  /// null si no lo definió. Es solo el valor de partida: el socio puede
  /// cambiarlo en su teléfono.
  final int? descansoSeg;

  /// Rutinas por tiempo: segundos de trabajo (null = por repeticiones). En
  /// ellas [descansoSeg] es el descanso después del ejercicio.
  final int? trabajoSeg;

  /// Peso sugerido por el gimnasio (kg), si lo fijó.
  final double? pesoKg;

  /// Tempo de cada repetición: segundos al bajar y al subir (ej. 5 y 1).
  final int? tempoBajadaSeg;
  final int? tempoSubidaSeg;

  /// Ritmo de ejecución: LENTO, MODERADO, RAPIDO o EXPLOSIVO.
  final String? velocidad;

  /// Esfuerzo objetivo (1 a 10, escala de Borg).
  final int? rpe;

  /// El gimnasio lo indicó con cada lado (30 s por lado...): cuenta doble.
  final bool porLado;

  /// Se hace un lado a la vez (curl con mancuerna a un brazo, zancada…): cada
  /// serie registra las repeticiones del lado izquierdo y del derecho.
  final bool unilateral;

  Ejercicio({
    required this.id,
    required this.nombre,
    required this.series,
    required this.repeticiones,
    this.observaciones,
    this.catalogoId,
    this.imagenUrl,
    this.videoUrl,
    this.descansoSeg,
    this.trabajoSeg,
    this.pesoKg,
    this.tempoBajadaSeg,
    this.tempoSubidaSeg,
    this.velocidad,
    this.rpe,
    this.porLado = false,
    this.unilateral = false,
    List<Marca>? marcas,
  }) : marcas = marcas ?? [];

  bool get tieneVideo => (videoUrl ?? '').isNotEmpty;

  /// Tiene tempo o velocidad indicados por el gimnasio.
  bool get tieneRitmo =>
      (tempoBajadaSeg ?? 0) > 0 ||
      (tempoSubidaSeg ?? 0) > 0 ||
      (velocidad ?? '').isNotEmpty;

  /// Mejor marca histórica (mayor peso) = récord personal.
  Marca? get mejorMarca {
    if (marcas.isEmpty) return null;
    return marcas.reduce((a, b) => a.peso >= b.peso ? a : b);
  }

  /// Última marca registrada por fecha.
  Marca? get ultimaMarca {
    if (marcas.isEmpty) return null;
    return marcas.reduce((a, b) => a.fecha.isAfter(b.fecha) ? a : b);
  }

  /// Marcas ordenadas cronológicamente (para gráficos de progreso).
  List<Marca> get marcasOrdenadas {
    final lista = [...marcas]..sort((a, b) => a.fecha.compareTo(b.fecha));
    return lista;
  }

  /// Marca de la sesión anterior (penúltima por fecha), para comparar el avance.
  Marca? get marcaAnterior {
    if (marcas.length < 2) return null;
    final ord = marcasOrdenadas;
    return ord[ord.length - 2];
  }
}
