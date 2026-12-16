/// Guía de uso del editor de rutinas: para qué sirve cada tipo de bloque, cómo
/// se arma y qué significa cada cuadro, más la leyenda común.
///
/// Mismo texto que `src/components/Rutinas/guiaRutinas.js` del sistema web, salvo
/// la fila de ejercicios y la línea de tiempo con nombres, que solo tiene el web.
class GuiaTipo {
  final String para;
  final String cuando;
  final List<String> pasos;
  final List<(String, String)> cuadros;
  final String? nota;

  const GuiaTipo({required this.para, required this.cuando, required this.pasos, required this.cuadros, this.nota});
}

const guiaTipos = <String, GuiaTipo>{
  'MUSCULACION': GuiaTipo(
    para: 'Ganar fuerza y músculo trabajando ejercicio por ejercicio.',
    cuando: 'La base de cualquier rutina de gimnasio: pesas, máquinas, peso corporal.',
    pasos: [
      'Agrega los ejercicios en el orden en que se hacen.',
      'A cada uno ponle series, repeticiones y, si quieres, el peso.',
      'El descanso entre series es el que se usa por defecto; el socio puede cambiarlo en la app.',
    ],
    cuadros: [
      ('Series', 'Cuántas veces se repite el ejercicio.'),
      ('Reps', 'Repeticiones de cada serie.'),
      ('Peso', 'Kilos sugeridos. Vacío = el socio elige.'),
      ('Descanso', 'Segundos de pausa entre una serie y la siguiente.'),
      ('Tempo ↓ ↑', 'Segundos al bajar y al subir en cada repetición (ej. baja en 3, sube en 1).'),
      ('Velocidad', 'Ritmo de ejecución: lento, moderado, rápido o explosivo.'),
    ],
  ),
  'CIRCUITO': GuiaTipo(
    para: 'Trabajar todo el cuerpo y la resistencia sin parar entre ejercicios.',
    cuando: 'Clases funcionales, quema de grasa, días con poco tiempo.',
    pasos: [
      'Agrega los ejercicios: se hacen uno tras otro sin descanso largo.',
      'Cada ejercicio va por tiempo, por repeticiones o ambos.',
      'Indica cuántas rondas se repite la secuencia completa.',
    ],
    cuadros: [
      ('Rondas', 'Cuántas veces se recorre la lista completa de ejercicios.'),
      ('Descanso entre rondas', 'Pausa al terminar cada vuelta, antes de empezar la siguiente.'),
      ('Trabajo', 'Segundos que dura el ejercicio. Vacío = va por repeticiones.'),
      ('Reps', 'Repeticiones a completar.'),
      ('Descanso después', 'Pausa corta antes del siguiente ejercicio.'),
      ('Aplicar a todos', 'Pone el mismo trabajo y descanso a todos los ejercicios de una vez.'),
    ],
  ),
  'HIIT': GuiaTipo(
    para: 'Intervalos cortos a máxima intensidad alternados con recuperación: mucho trabajo en poco tiempo.',
    cuando: 'Mejorar la capacidad cardiovascular y quemar calorías. Siempre con calentamiento antes.',
    pasos: [
      'Elige un protocolo (Tabata, 30/30...) o define tus tiempos.',
      'Agrega los ejercicios que se turnan: de cuerpo completo y fáciles de hacer rápido.',
      'Todos los ejercicios usan el mismo intervalo de trabajo y recuperación.',
      'Agrega calentamiento y vuelta a la calma con un clic.',
    ],
    cuadros: [
      ('Protocolo', 'Combinación conocida de trabajo, recuperación e intervalos, con su nivel.'),
      ('Trabajo', 'Segundos de esfuerzo al máximo en cada intervalo.'),
      ('Recuperación', 'Segundos de pausa entre intervalos.'),
      ('Vueltas', 'Cuántas veces se recorre la lista de ejercicios (intervalos = ejercicios × vueltas).'),
      ('Tipo de recuperación', 'Activa: moviéndose suave. Pasiva: quieto.'),
      ('Barra de colores', 'Cada tramo de color es trabajo; cada tramo gris, recuperación.'),
      ('Relación', 'Trabajo frente a recuperación: 2:1 es exigente, 1:2 es para empezar.'),
      ('Repetir el bloque', 'Crea series del bloque con descanso entre ellas (ej. 3 Tabatas).'),
    ],
  ),
  'EMOM': GuiaTipo(
    para: 'Every Minute On the Minute: al inicio de cada minuto se hace una tarea y se descansa lo que sobre.',
    cuando: 'Trabajar con ritmo constante: técnica, fuerza o resistencia controlada por el reloj.',
    pasos: [
      'Elige un protocolo o define el intervalo y el tiempo total.',
      'Agrega los ejercicios: se turnan minuto a minuto (A, B, A, B...).',
      'Pon repeticiones que dejen descanso dentro del minuto: el sistema te dice cuánto queda.',
    ],
    cuadros: [
      ('Intervalo', 'Cada cuántos segundos empieza una tarea nueva (60 = cada minuto).'),
      ('Tiempo total', 'Minutos que dura el bloque.'),
      ('Grilla de minutos', 'Qué ejercicio toca en cada intervalo; cada letra es un ejercicio.'),
      ('Estimación por ejercicio', 'Verde: deja buen descanso. Rojo: casi no queda descanso. Ámbar: muy corto.'),
      ('Usar N reps', 'Ajusta las repeticiones para que la tarea ocupe alrededor del 60 % del intervalo.'),
    ],
  ),
  'AMRAP': GuiaTipo(
    para: 'As Many Rounds As Possible: completar tantas rondas de la secuencia como se pueda en un tiempo límite.',
    cuando: 'Medir y mejorar la resistencia: el socio marca su ritmo y compara su resultado.',
    pasos: [
      'Elige un protocolo o el tiempo límite.',
      'Agrega de 2 a 5 ejercicios con sus repeticiones.',
      'El resultado se anota como rondas completas más repeticiones de la ronda incompleta.',
    ],
    cuadros: [
      ('Tiempo límite', 'Minutos para hacer todas las rondas posibles.'),
      ('Ronda estimada', 'Cuánto tarda una vuelta a la secuencia, contando los cambios.'),
      ('Rondas', 'Cuántas vueltas caben aproximadamente en el tiempo.'),
      ('Repetir el bloque', 'AMRAP por intervalos: varias series con descanso entre ellas.'),
    ],
  ),
  'ESTACIONES': GuiaTipo(
    para: 'Cada ejercicio es una estación: se trabaja un tiempo en cada una y se rota a la siguiente.',
    cuando: 'Clases grupales con varias personas a la vez en distintos equipos.',
    pasos: [
      'Agrega una estación por ejercicio con su tiempo de trabajo.',
      'Indica la rotación (tiempo para cambiar de estación) y las vueltas.',
    ],
    cuadros: [
      ('Vueltas', 'Cuántas veces se recorren todas las estaciones.'),
      ('Trabajo', 'Segundos en cada estación.'),
      ('Rotación', 'Segundos para pasar a la siguiente estación.'),
    ],
  ),
  'CALENTAMIENTO': GuiaTipo(
    para: 'Preparar el cuerpo: subir el pulso y la temperatura antes de entrenar.',
    cuando: 'Siempre al inicio del día, sobre todo antes de HIIT o cargas pesadas.',
    pasos: [
      'Agrega ejercicios suaves por tiempo (trote, saltos suaves, movilidad).',
      'Unos 5 a 10 minutos en total, a esfuerzo bajo (RPE 3 a 4).',
    ],
    cuadros: [
      ('Trabajo', 'Segundos de cada ejercicio.'),
      ('Rondas', 'Normalmente 1 vuelta.'),
    ],
    nota: 'No cuenta en el máximo de ejercicios por día del nivel.',
  ),
  'MOVILIDAD': GuiaTipo(
    para: 'Mejorar el rango de movimiento de las articulaciones.',
    cuando: 'Dinámica antes de entrenar; estiramiento estático al final del día.',
    pasos: [
      'Elige el modo: el sistema propone estático si va después del entrenamiento y dinámico si va antes.',
      'Agrega los ejercicios: los estiramientos suelen ir por lado.',
      'Mantén el esfuerzo suave (RPE 2 a 4): tensión sin dolor.',
    ],
    cuadros: [
      ('Modo', 'Dinámica (movimientos controlados), rotaciones articulares o estiramiento estático (sostener).'),
      ('Sostener', 'Segundos que se mantiene la posición (30 s es suficiente).'),
      ('Reps', 'Repeticiones del movimiento (modo dinámico).'),
      ('Transición', 'Segundos para pasar al siguiente ejercicio.'),
      ('Vueltas', 'Cuántas veces se repite la lista.'),
    ],
    nota: 'No cuenta en el máximo de ejercicios por día del nivel.',
  ),
  'ESTABILIDAD': GuiaTipo(
    para: 'Equilibrio y control del cuerpo: prevenir lesiones y mejorar la postura.',
    cuando: 'Como bloque complementario o para principiantes y adultos mayores.',
    pasos: [
      'Agrega ejercicios de equilibrio por tiempo o repeticiones (apoyo en una pierna, planchas...).',
      'Indica las rondas y los descansos.',
    ],
    cuadros: [
      ('Trabajo', 'Segundos que se sostiene el ejercicio.'),
      ('Reps', 'Repeticiones a completar.'),
      ('Rondas', 'Cuántas veces se repite la lista.'),
    ],
  ),
  'CORE': GuiaTipo(
    para: 'Fortalecer abdomen, zona lumbar y cadera.',
    cuando: 'Al final de la sesión o como bloque propio dos o tres veces por semana.',
    pasos: [
      'Agrega ejercicios de core por tiempo (planchas) o por repeticiones (crunch, puente).',
      'Indica las rondas y los descansos.',
    ],
    cuadros: [
      ('Trabajo', 'Segundos de cada ejercicio.'),
      ('Reps', 'Repeticiones a completar.'),
      ('Rondas', 'Cuántas veces se repite la lista.'),
    ],
  ),
};

/// Cuadros que aparecen en todos los tipos.
const leyendaComun = [
  ('Grupo muscular', 'Filtra el buscador de ejercicios de esa fila.'),
  ('Ejercicio', 'Búscalo en el catálogo o escríbelo. Si no está, el ícono naranja lo crea con imágenes.'),
  ('Por lado', 'Se hace con cada lado (30 s por lado, 10 zancadas por lado): el tiempo cuenta doble.'),
  ('RPE', 'Esfuerzo que se pide, del 1 al 10 (escala de Borg). Ver la escala abajo.'),
  ('Observaciones', 'Indicaciones para el socio: técnica, variantes, cuidados.'),
  ('Descanso al terminar', 'Pausa antes del siguiente bloque del mismo día.'),
  ('Duración', 'Se calcula sola con el trabajo, los descansos y las rondas.'),
  ('Nivel de la rutina', 'Aplica las restricciones de Configuración > Configuración de rutinas (ejercicios por día, tipos y nivel).'),
];

/// Colores de los mensajes del editor (ARGB) y su significado.
const leyendaAvisos = [
  (0xFFB45309, 'Ámbar: consejo. No impide guardar.'),
  (0xFFB91C1C, 'Rojo: el ejercicio no está permitido en el nivel o casi no deja descanso.'),
  (0xFF166534, 'Verde: está bien planteado.'),
];
