import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/metodologia.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/motor_rutina.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/formatos.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/hiit.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/formatos_admin.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/hiit_admin.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/rutina_admin.dart';

// Mismos casos que tests/rutinas/pruebas_rutinas_funcionales.php del sistema
// web: los tres motores (PHP, JS y Dart) deben dar la misma duración.

PlanEjercicio ej(String n, {int? t, int? d, int r = 0, int s = 0}) =>
    PlanEjercicio(nombre: n, trabajoSeg: t, descansoSeg: d, repeticiones: r, series: s);

final circuitoEjemplo = PlanBloque(
  tipo: 'CIRCUITO',
  diaSemana: 'Lunes',
  nombre: 'Circuito A',
  rondas: 3,
  descansoRondaSeg: 60,
  ejercicios: [
    ej('Sentadillas', t: 30, d: 15),
    ej('Flexiones', t: 30, d: 15),
    ej('Jumping jacks', t: 30, d: 15),
    ej('Plancha abdominal', t: 30),
  ],
);

void main() {
  test('circuito del ejemplo: 4 x 30 s, 15 s, 60 s entre rondas, 3 rondas = 615 s', () {
    final plan = PlanRutina(nombre: 'x', bloques: [circuitoEjemplo]);
    expect(MotorRutina.duracionEstimada(plan), 615);
    final pasos = MotorRutina.expandirDia(plan.bloques);
    // 12 trabajos + 9 descansos + 2 descansos entre rondas
    expect(pasos.length, 23);
    expect(pasos.where((p) => p.fase == FasePaso.descansoRonda).length, 2);
    expect(pasos.last.fase, FasePaso.trabajo); // la última ronda no descansa
  });

  test('varios bloques el mismo día y tipos distintos en la semana', () {
    final plan = PlanRutina(
      nombre: 'Semana',
      bloques: [
        PlanBloque(
          tipo: 'HIIT',
          diaSemana: 'Lunes',
          rondas: 2,
          descansoBloqueSeg: 60,
          ejercicios: [ej('Skipping', t: 20, d: 10), ej('Burpees', t: 20)],
        ),
        circuitoEjemplo,
        PlanBloque(
          diaSemana: 'Martes',
          ejercicios: [ej('Press banca', s: 4, r: 10, d: 90)],
        ),
        PlanBloque(
          tipo: 'AMRAP',
          diaSemana: 'Jueves',
          tiempoLimiteSeg: 600,
          ejercicios: [ej('Pull ups', r: 5)],
        ),
      ],
    );
    expect(plan.tipo, 'MIXTO');
    expect(plan.sesiones.map((s) => s.dia), ['Lunes', 'Martes', 'Jueves']);
    // Lunes: HIIT 100 + 60 de descanso + circuito 615
    expect(plan.sesiones.first.duracion, 775);
    // Martes: 4 x (30 + 90) - 90
    expect(plan.sesiones[1].duracion, 390);
    expect(MotorRutina.duracionEstimada(plan), 775);
    expect(MotorRutina.validar(plan), isNull);
  });

  test('EMOM de 10 minutos turna los ejercicios minuto a minuto', () {
    final plan = PlanRutina(
      nombre: 'x',
      bloques: [
        PlanBloque(
          tipo: 'EMOM',
          tiempoLimiteSeg: 600,
          intervaloSeg: 60,
          ejercicios: [ej('Burpees', r: 10), ej('Swing', r: 15)],
        ),
      ],
    );
    final pasos = MotorRutina.expandirDia(plan.bloques);
    expect(MotorRutina.duracionEstimada(plan), 600);
    expect(pasos.length, 10);
    expect(pasos[1].ejercicio!.nombre, 'Swing');
    expect(pasos[2].ronda, 2);
  });

  test('validaciones como en el backend', () {
    PlanRutina con(PlanBloque b) => PlanRutina(nombre: 'x', bloques: [b]);
    expect(
      MotorRutina.validar(con(PlanBloque(tipo: 'AMRAP', ejercicios: [ej('X', r: 5)]))),
      contains('tiempo límite'),
    );
    expect(
      MotorRutina.validar(con(PlanBloque(tipo: 'HIIT', rondas: 3, ejercicios: [ej('X', r: 5)]))),
      contains('tiempo de trabajo'),
    );
    expect(
      MotorRutina.validar(con(PlanBloque(tipo: 'CIRCUITO', rondas: 3, ejercicios: [ej('X')]))),
      isNotNull,
    );
    expect(
      MotorRutina.validar(
        con(PlanBloque(tipo: 'EMOM', intervaloSeg: 60, ejercicios: [ej('X', t: 90)])),
      ),
      contains('intervalo'),
    );
  });

  test('el JSON del entrenador manda el tipo de cada bloque ordenado por semana', () {
    final r = RutinaAdmin(
      nombre: 'x',
      dias: [
        DiaAdmin.nuevo('Martes', 'MUSCULACION')..ejercicios.add(EjercicioAdmin(nombre: 'Remo', series: 3, repeticiones: 10)),
        DiaAdmin.nuevo('Lunes', 'HIIT')..ejercicios.add(EjercicioAdmin(nombre: 'Burpees', trabajoSeg: 30)),
        DiaAdmin.nuevo('Lunes', 'CIRCUITO')..ejercicios.add(EjercicioAdmin(nombre: 'Sentadillas', trabajoSeg: 30)),
      ],
    );
    final json = r.toJson();
    expect(json['tipo'], 'MIXTO');
    final dias = json['dias'] as List;
    expect([for (final d in dias) '${d['dia_semana']}-${d['tipo']}'], [
      'Lunes-HIIT',
      'Lunes-CIRCUITO',
      'Martes-MUSCULACION',
    ]);
  });

  // Mismo caso que el PHP y el web: 3 x (10 reps x (5 + 1) s + 60) - 60 = 300.
  test('el tempo (baja 5 s, sube 1 s) cuenta en la duración', () {
    const sentadilla = PlanEjercicio(
      nombre: 'Sentadilla lenta',
      series: 3,
      repeticiones: 10,
      descansoSeg: 60,
      tempoBajadaSeg: 5,
      tempoSubidaSeg: 1,
      velocidad: 'LENTO',
    );
    final plan = PlanRutina(nombre: 'x', bloques: [
      PlanBloque(tipo: 'MUSCULACION', diaSemana: 'Lunes', ejercicios: [sentadilla]),
    ]);
    expect(MotorRutina.segundosPorRep(sentadilla), 6);
    expect(MotorRutina.duracionEstimada(plan), 300);
    // Sin tempo sigue siendo 3 s por repetición.
    expect(MotorRutina.segundosPorRep(ej('Remo', r: 10, s: 3)), 3);
    expect(sentadilla.medida(), '10 reps · ↓5 s ↑1 s · Lento');
    expect(Tempo.largo(5, 1), 'Baja en 5 s · sube en 1 s');
    expect(Tempo.ritmo(null, null, 'RAPIDO'), 'Rápido');
    expect(Tempo.ritmo(null, null, null), '');
  });

  test('validaciones de tempo y velocidad como en el backend', () {
    PlanRutina con(PlanEjercicio e) =>
        PlanRutina(nombre: 'x', bloques: [PlanBloque(tipo: 'MUSCULACION', ejercicios: [e])]);
    expect(
      MotorRutina.validar(con(const PlanEjercicio(nombre: 'X', series: 3, repeticiones: 10, tempoBajadaSeg: 45))),
      contains('tempo'),
    );
    expect(
      MotorRutina.validar(con(const PlanEjercicio(nombre: 'X', series: 3, repeticiones: 10, velocidad: 'TURBO'))),
      contains('velocidad'),
    );
    expect(
      MotorRutina.validar(con(const PlanEjercicio(
          nombre: 'X', series: 3, repeticiones: 10, tempoBajadaSeg: 5, tempoSubidaSeg: 1, velocidad: 'EXPLOSIVO'))),
      isNull,
    );
  });

  test('el entrenador envía y recibe el tempo y la velocidad', () {
    final e = EjercicioAdmin(
      nombre: 'Saltos',
      series: 3,
      repeticiones: 12,
      tempoBajadaSeg: 2,
      tempoSubidaSeg: 1,
      velocidad: 'RAPIDO',
    );
    final json = e.toJson(0);
    expect(json['tempo_bajada_seg'], 2);
    expect(json['tempo_subida_seg'], 1);
    expect(json['velocidad'], 'RAPIDO');
    final leido = EjercicioAdmin.fromJson(json);
    expect(leido.tempoBajadaSeg, 2);
    expect(leido.plan.velocidad, 'RAPIDO');
    expect(leido.copia().tempoSubidaSeg, 1);
    // Sin tempo no se manda nada.
    expect(EjercicioAdmin(nombre: 'Remo').toJson(0).containsKey('tempo_bajada_seg'), isFalse);
  });

  group('tipos nuevos, RPE y restricciones por nivel', () {
    test('calentamiento, movilidad, estabilidad y core se recorren como circuito', () {
      for (final tipo in ['CALENTAMIENTO', 'MOVILIDAD', 'ESTABILIDAD', 'CORE']) {
        final m = Metodologia.de(tipo);
        expect(m.valor, tipo);
        expect(m.forma, FormaMetodologia.circuito);
        final bloque = PlanBloque(
          tipo: tipo,
          rondas: 2,
          descansoRondaSeg: 30,
          ejercicios: const [
            PlanEjercicio(nombre: 'Plancha', trabajoSeg: 30, descansoSeg: 10),
            PlanEjercicio(nombre: 'Puente', trabajoSeg: 40),
          ],
        );
        expect(MotorRutina.duracionBloque(bloque), 2 * (30 + 10 + 40) + 30);
      }
    });

    test('calentamiento y movilidad no cuentan en el máximo por día', () {
      expect(Metodologia.de('CALENTAMIENTO').sinLimite, isTrue);
      expect(Metodologia.de('MOVILIDAD').sinLimite, isTrue);
      expect(Metodologia.de('CORE').sinLimite, isFalse);
      expect(Metodologia.de('MUSCULACION').sinLimite, isFalse);
    });

    test('la escala de Borg ubica cada valor en su banda', () {
      expect(Rpe.texto(2), 'RPE 2 · Muy ligero');
      expect(Rpe.texto(7), 'RPE 7 · Fuerte');
      expect(Rpe.texto(10), 'RPE 10 · Muy fuerte a máximo');
      expect(Rpe.texto(null), '');
      expect(Rpe.banda(11), isNull);
      expect(const PlanEjercicio(nombre: 'Remo', repeticiones: 10, rpe: 7).medida(), '10 reps · RPE 7');
    });

    test('un RPE fuera de la escala no valida', () {
      const plan = PlanRutina(nombre: 'x', bloques: [
        PlanBloque(ejercicios: [PlanEjercicio(nombre: 'Remo', series: 3, repeticiones: 10, rpe: 11)]),
      ]);
      expect(MotorRutina.validar(plan), contains('RPE'));
    });

    test('la regla del nivel acota el catálogo y deja pasar lo sin clasificar', () {
      final regla = ReglaNivel.fromJson({
        'nivel': 'PRINCIPIANTE',
        'max_ejercicios_dia': '2',
        'tipos_ejercicio': 'AISLADO,CORE',
        'nivel_ejercicio_max': 'PRINCIPIANTE',
      });
      expect(regla.maxEjerciciosDia, 2);
      expect(regla.permite(nivel: 'PRINCIPIANTE', tipo: 'AISLADO'), isTrue);
      expect(regla.permite(), isTrue);
      expect(regla.permite(tipo: 'COMPUESTO'), isFalse);
      expect(regla.permite(nivel: 'INTERMEDIO'), isFalse);
      expect(regla.resumen, 'Hasta 2 ejercicios por día · Aislado, Core · ejercicios hasta nivel Principiante');
      final libre = ReglaNivel.fromJson({
        'nivel': 'AVANZADO',
        'max_ejercicios_dia': null,
        'tipos_ejercicio': 'COMPUESTO',
        'nivel_ejercicio_max': 'AVANZADO',
      });
      expect(libre.maxEjerciciosDia, isNull);
      expect(libre.permite(nivel: 'AVANZADO', tipo: 'COMPUESTO'), isTrue);
    });

    test('el RPE viaja del servidor al plan y de vuelta', () {
      final e = EjercicioAdmin.fromJson({'nombre': 'Remo', 'series': 3, 'repeticiones': 10, 'rpe': '7'});
      expect(e.rpe, 7);
      expect(e.copia().rpe, 7);
      expect(e.plan.rpe, 7);
      expect(e.toJson(1)['rpe'], 7);
      expect(EjercicioAdmin(nombre: 'x').toJson(1).containsKey('rpe'), isFalse);
    });
  });

  group('HIIT', () {
    DiaAdmin tabata() {
      final b = DiaAdmin.nuevo('Lunes', 'HIIT')
        ..ejercicios.addAll([EjercicioAdmin(nombre: 'Burpees'), EjercicioAdmin(nombre: 'Sentadilla con salto')]);
      b.aplicarProtocolo(Hiit.protocolo('TABATA')!);
      return b;
    }

    test('Tabata: 8 intervalos de 20/10 y dura lo mismo que en el web', () {
      final b = tabata();
      expect(b.rondas, 4);
      expect(b.intervalosHiit, 8);
      expect(b.protocoloHiit, 'TABATA');
      expect(b.trabajoDuroHiit, 160);
      expect(MotorRutina.duracionBloque(b.plan), 8 * 20 + 7 * 10);
    });

    test('relación trabajo:recuperación', () {
      expect(Hiit.relacion(20, 10), '2:1');
      expect(Hiit.relacion(30, 30), '1:1');
      expect(Hiit.relacion(30, 60), '1:2');
      expect(Hiit.relacion(60, 75), '1:1,3');
    });

    test('protocolo según el nivel y personalizado', () {
      expect(Hiit.porNivel('PRINCIPIANTE').valor, 'PRINCIPIANTE');
      expect(Hiit.porNivel('AVANZADO').valor, 'TABATA');
      expect(Hiit.porNivel(null).valor, '30_30');
      final b = tabata()..aplicarIntervalo(25, 10);
      expect(b.protocoloHiit, Hiit.personalizado);
    });

    test('avisos: tiempos distintos, principiantes y trabajo del día', () {
      final b = tabata();
      b.ejercicios[1].trabajoSeg = 40;
      expect(b.avisosHiit([b], null).first, contains('distintos'));
      b.aplicarIntervalo(30, 15);
      expect(b.avisosHiit([b], 'PRINCIPIANTE').any((a) => a.contains('principiantes')), isTrue);
      b
        ..aplicarIntervalo(60, 60)
        ..rondas = 30;
      expect(b.avisosHiit([b], null).any((a) => a.contains('30 min')), isTrue);
    });

    test('calentamiento antes y recuperación de ida y vuelta', () {
      final b = tabata()..recuperacion = 'PASIVA';
      final cal = calentamientoHiit('Lunes');
      expect(b.tieneCalentamiento([cal, b]), isTrue);
      expect(b.tieneCalentamiento([b, cal]), isFalse);
      final json = b.toJson(1);
      expect(json['recuperacion'], 'PASIVA');
      expect(DiaAdmin.fromJson(Map<String, dynamic>.from(json)).recuperacion, 'PASIVA');
      expect(b.copia().recuperacion, 'PASIVA');
      expect(b.plan.recuperacion, 'PASIVA');
      final pasos = MotorRutina.expandirBloque(b.plan, 0);
      expect(pasos.where((p) => p.esDescanso).every((p) => p.recuperacion == 'PASIVA'), isTrue);
      expect(Hiit.etiquetaRecuperacion('ACTIVA'), 'RECUPERACIÓN ACTIVA');
    });
  });

  group('EMOM, AMRAP, Movilidad y por lado', () {
    EjercicioAdmin ej(String n, {int reps = 0, int? trabajo, bool lado = false}) =>
        EjercicioAdmin(nombre: n, repeticiones: reps, trabajoSeg: trabajo, porLado: lado);

    test('por lado cuenta doble en los pasos y en la duración (igual que PHP y web)', () {
      final b = DiaAdmin(diaSemana: 'Lunes', tipo: 'MOVILIDAD', rondas: 2, descansoRondaSeg: 10, ejercicios: [
        ej('Isquios', trabajo: 30, lado: true)..descansoSeg = 10,
        ej('Cuádriceps', trabajo: 30, lado: true),
      ]);
      expect(MotorRutina.duracionBloque(b.plan), 2 * (60 + 10 + 60) + 10);
      expect(MotorRutina.trabajoEstimado(const PlanEjercicio(nombre: 'x', repeticiones: 10, porLado: true)), 60);
      expect(b.toJson(1)['ejercicios'][0]['por_lado'], 1);
      expect(EjercicioAdmin.fromJson({'nombre': 'x', 'por_lado': true}).porLado, isTrue);
    });

    test('EMOM: protocolo, intervalos, estimación y tiempo parejo', () {
      final b = DiaAdmin(diaSemana: 'Lunes', tipo: 'EMOM', ejercicios: [
        ej('Burpees', reps: 10),
        ej('Swing', reps: 18),
        ej('Remo', reps: 12),
      ]);
      b.aplicarProtocoloEmom(Emom.protocolos.first);
      expect(b.protocoloEmom, 'EMOM_10');
      expect(b.intervalosEmom, 10);
      expect(b.estimacionEmom(b.ejercicios[0]).estado, 'ok');
      expect(b.estimacionEmom(b.ejercicios[1]).estado, 'sin_descanso');
      expect(b.repsSugeridasEmom(b.ejercicios[1]), 12);
      expect(b.tiempoParejoEmom, 720);
      expect(b.avisosEmom.length, 2);
      expect(MotorRutina.duracionBloque(b.plan), 600);
    });

    test('AMRAP: ronda estimada, rondas y avisos', () {
      final b = DiaAdmin(diaSemana: 'Lunes', tipo: 'AMRAP', ejercicios: [ej('Flexiones', reps: 10), ej('Sentadillas', reps: 15)]);
      b.aplicarProtocoloAmrap(Amrap.protocolos[2]);
      expect(b.protocoloAmrap, 'MEDIO');
      expect(b.rondaAmrap, 30 + 45 + 10);
      expect(b.rondasAmrap, 8);
      expect(b.avisosAmrap, isEmpty);
      b.ejercicios
        ..clear()
        ..add(ej('Saltos', reps: 3));
      expect(b.avisosAmrap.any((a) => a.contains('2 a 5')), isTrue);
    });

    test('Movilidad: modo según el lugar en el día y avisos', () {
      final fuerza = DiaAdmin(diaSemana: 'Lunes', ejercicios: [EjercicioAdmin(nombre: 'Press', series: 3, repeticiones: 10)]);
      final mov = DiaAdmin(diaSemana: 'Lunes', tipo: 'MOVILIDAD', ejercicios: [ej('Isquios'), ej('Pecho')]);
      expect(mov.modoSegunPosicion([fuerza, mov]).valor, 'ESTATICA');
      expect(mov.modoSegunPosicion([mov, fuerza]).valor, 'DINAMICA');
      mov.aplicarModoMovilidad(Movilidad.modo('ESTATICA')!);
      expect(mov.modoMovilidad, 'ESTATICA');
      expect(mov.avisosMovilidad([mov, fuerza]).first, contains('restar fuerza'));
      expect(mov.avisosMovilidad([fuerza, mov]), isEmpty);
      mov.aplicarModoMovilidad(Movilidad.modo('ARTICULAR')!);
      expect(mov.modoMovilidad, 'ARTICULAR');
      mov.aplicarModoMovilidad(Movilidad.modo('DINAMICA')!);
      expect(mov.avisosMovilidad([fuerza, mov]).first, contains('estático'));
    });
  });
}
