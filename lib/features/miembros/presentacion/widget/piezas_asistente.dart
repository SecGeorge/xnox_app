import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';

/// Piezas de los asistentes de registro y cobro: pasos con nombre, pie con
/// "Atrás" y el botón principal, opciones grandes y preguntas de sí o no.
/// Pensadas para que recepción las use sin leer instrucciones.

/// Pasos numerados con su nombre: "① Datos ─ ② Salud ─ ③ Foto".
class PasosAsistente extends StatelessWidget {
  final List<String> pasos;
  final int actual;

  const PasosAsistente({super.key, required this.pasos, required this.actual});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < pasos.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 18),
                color: i <= actual ? AppColores.primario : AppColores.borde,
              ),
            ),
          _Paso(numero: i + 1, texto: pasos[i], estado: i.compareTo(actual)),
        ],
      ],
    );
  }
}

class _Paso extends StatelessWidget {
  final int numero;
  final String texto;

  /// -1 hecho, 0 actual, 1 pendiente.
  final int estado;

  const _Paso({required this.numero, required this.texto, required this.estado});

  @override
  Widget build(BuildContext context) {
    final activo = estado <= 0;
    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: activo ? AppColores.primario : AppColores.superficie,
            border: Border.all(color: activo ? AppColores.primario : AppColores.borde, width: 2),
          ),
          child: estado < 0
              ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
              : Text(
                  '$numero',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: activo ? Colors.white : AppColores.textoSecundario,
                  ),
                ),
        ),
        const SizedBox(height: 4),
        Text(
          texto,
          style: TextStyle(
            fontSize: 12,
            fontWeight: estado == 0 ? FontWeight.w800 : FontWeight.w600,
            color: estado == 0 ? AppColores.primario : AppColores.textoSecundario,
          ),
        ),
      ],
    );
  }
}

/// Pie fijo: "Atrás" (si hay a dónde volver) y el botón que avanza.
class PieAsistente extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onSiguiente;
  final VoidCallback? onAtras;
  final bool cargando;

  const PieAsistente({
    super.key,
    required this.texto,
    required this.icono,
    required this.onSiguiente,
    this.onAtras,
    this.cargando = false,
  });

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppEspaciado.radio));
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppEspaciado.md,
        AppEspaciado.sm + 4,
        AppEspaciado.md,
        AppEspaciado.sm + 4 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: AppColores.superficie,
        border: Border(top: BorderSide(color: AppColores.borde)),
      ),
      child: Row(
        children: [
          if (onAtras != null) ...[
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: cargando ? null : onAtras,
                style: OutlinedButton.styleFrom(shape: forma, padding: const EdgeInsets.symmetric(horizontal: 14)),
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                label: const Text('Atrás'),
              ),
            ),
            const SizedBox(width: AppEspaciado.sm),
          ],
          Expanded(
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: cargando ? null : onSiguiente,
                style: ElevatedButton.styleFrom(shape: forma),
                child: cargando
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              texto,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(icono, size: 20),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Título grande de lo que se pide en el paso, con una línea de ayuda.
class TituloPaso extends StatelessWidget {
  final String titulo;
  final String? ayuda;

  const TituloPaso(this.titulo, {super.key, this.ayuda});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppEspaciado.sm + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColores.textoPrincipal),
          ),
          if (ayuda != null) ...[
            const SizedBox(height: 2),
            Text(ayuda!, style: const TextStyle(fontSize: 13, color: AppColores.textoSecundario, height: 1.3)),
          ],
        ],
      ),
    );
  }
}

/// Opción grande para tocar: icono, nombre, detalle y, a la derecha, un dato
/// (precio, cupos...). La elegida se marca con borde y un check.
class OpcionGrande extends StatelessWidget {
  final IconData? icono;
  final String titulo;
  final String? detalle;
  final String? dato;
  final bool elegida;
  final VoidCallback? onTap;
  final Color? colorDetalle;

  const OpcionGrande({
    super.key,
    this.icono,
    required this.titulo,
    this.detalle,
    this.dato,
    required this.elegida,
    required this.onTap,
    this.colorDetalle,
  });

  @override
  Widget build(BuildContext context) {
    final radio = BorderRadius.circular(AppEspaciado.radioSm + 2);
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: radio,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: elegida ? AppColores.primario.withValues(alpha: 0.06) : AppColores.superficie,
            borderRadius: radio,
            border: Border.all(color: elegida ? AppColores.primario : AppColores.borde, width: elegida ? 2 : 1),
          ),
          child: Row(
            children: [
              if (icono != null) ...[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: (elegida ? AppColores.primario : AppColores.textoSecundario).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icono, size: 20, color: elegida ? AppColores.primario : AppColores.textoSecundario),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColores.textoPrincipal),
                    ),
                    if (detalle != null && detalle!.isNotEmpty)
                      Text(
                        detalle!,
                        style: TextStyle(fontSize: 12.5, color: colorDetalle ?? AppColores.textoSecundario),
                      ),
                  ],
                ),
              ),
              if (dato != null) ...[
                const SizedBox(width: 8),
                Text(dato!, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColores.primario)),
              ],
              const SizedBox(width: 8),
              Icon(
                elegida ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: elegida ? AppColores.primario : AppColores.borde,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dos o tres opciones cortas lado a lado (Hombre / Mujer, Sí / No...).
class BotonesEleccion<T> extends StatelessWidget {
  final List<(T valor, String texto, IconData? icono)> opciones;
  final T? elegido;
  final ValueChanged<T> onElegir;
  final bool error;

  const BotonesEleccion({
    super.key,
    required this.opciones,
    required this.elegido,
    required this.onElegir,
    this.error = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < opciones.length; i++) ...[
          if (i > 0) const SizedBox(width: AppEspaciado.sm),
          Expanded(child: _boton(opciones[i])),
        ],
      ],
    );
  }

  Widget _boton((T, String, IconData?) o) {
    final (valor, texto, icono) = o;
    final activo = elegido == valor;
    final radio = BorderRadius.circular(AppEspaciado.radioSm + 2);
    return InkWell(
      onTap: () => onElegir(valor),
      borderRadius: radio,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 50,
        decoration: BoxDecoration(
          color: activo ? AppColores.primario : AppColores.superficie,
          borderRadius: radio,
          border: Border.all(
            color: activo ? AppColores.primario : (error ? AppColores.error : AppColores.borde),
            width: activo ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icono != null) ...[
              Icon(icono, size: 20, color: activo ? Colors.white : AppColores.textoSecundario),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: activo ? Colors.white : AppColores.textoPrincipal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pregunta de sí o no con sus dos botones.
class PreguntaSiNo extends StatelessWidget {
  final String pregunta;
  final bool valor;
  final ValueChanged<bool> onCambiar;

  const PreguntaSiNo({super.key, required this.pregunta, required this.valor, required this.onCambiar});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(pregunta, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColores.textoPrincipal)),
        const SizedBox(height: 8),
        BotonesEleccion<bool>(
          opciones: const [(false, 'No', null), (true, 'Sí', null)],
          elegido: valor,
          onElegir: onCambiar,
        ),
      ],
    );
  }
}

/// Bloque blanco que agrupa lo de un paso.
class BloquePaso extends StatelessWidget {
  final List<Widget> children;

  const BloquePaso({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppEspaciado.md),
      decoration: BoxDecoration(
        color: AppColores.superficie,
        borderRadius: BorderRadius.circular(AppEspaciado.radio + 2),
        border: Border.all(color: AppColores.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// Fila "etiqueta ........ valor" de un resumen.
class FilaResumen extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final bool fuerte;
  final Color? color;

  const FilaResumen(this.etiqueta, this.valor, {super.key, this.fuerte = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              etiqueta,
              style: TextStyle(
                fontSize: fuerte ? 15 : 13.5,
                fontWeight: fuerte ? FontWeight.w700 : FontWeight.w400,
                color: fuerte ? AppColores.textoPrincipal : AppColores.textoSecundario,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              valor.isEmpty ? '—' : valor,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: fuerte ? 17 : 13.5,
                fontWeight: fuerte ? FontWeight.w800 : FontWeight.w600,
                color: color ?? AppColores.textoPrincipal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
