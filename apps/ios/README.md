# Ritual iOS

Aplicación independiente en SwiftUI para iOS 26 o posterior. El identificador mx.xelesta.ritual.native permite conservar la aplicación Flutter. No comparte contenedor, llavero, permisos ni avisos con ella. La importación admite un plan v1. Los registros exportados, las fotos y el historial de Flutter requieren una migración diferente que aún no se ofrece.

Desde esta carpeta, con el Xcode que tiene el SDK compatible y un simulador de prueba instalado, ejecuta

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
open Ritual.xcodeproj
xcrun swiftc Ritual/Domain.swift Ritual/ShoppingCore.swift Ritual/ChatLogic.swift Tests/main.swift -o /tmp/ritual-tests
/tmp/ritual-tests
/tmp/ritual-tests ../../contracts/example.json
xcodebuild -project Ritual.xcodeproj -scheme Ritual -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO test
```

El proyecto se incluye generado. Si cambias los archivos o los ajustes de project.yml, ejecuta xcodegen generate. Selecciona tu equipo localmente para firmar. No añadas identificadores de equipo ni perfiles al repositorio. Los escenarios simulados de interfaz están excluidos del binario físico.

## Primer uso

Abre **Ritual iOS** con el ícono de sol blanco. Elige **Importar mi plan** y selecciona el JSON privado en Archivos, de preferencia en En mi iPhone. Revisa el horario, las instrucciones, la evidencia y los días. Pulsa **Ver mi semana** y **Guardar plan**. También puedes comenzar con una rutina propia entrando a **Configura tu rutina**. En Ajustes prueba un aviso a diez segundos y autoriza notificaciones. Antes de activar los avisos regulares, desactiva el emisor anterior para evitar duplicados. No desinstales la otra versión si conserva datos que necesitas.

## Decisiones

- SwiftData contiene un estado cifrado y un objeto cifrado por evidencia. Se guardan juntos mediante un único save y se revierte el contexto si falla. AES-GCM autentica el identificador de cada objeto. La clave de Keychain queda vinculada al dispositivo. La carpeta se excluye del respaldo. Las exportaciones son JSON sin cifrar, sin imágenes.
- El motor usa la hora civil del plan y conserva la instantánea de cada sesión iniciada. Los cambios se aplican a fechas y franjas futuras. Las ventanas terminan al siguiente bloque o a medianoche. La regla de historial y las pruebas sintéticas equivalen al primer cliente. Se requiere mantener paridad mientras ambos clientes coexistan.
- UserNotifications programa un máximo de 60 avisos para hoy y los siete días siguientes. Los avisos se reconcilian al cambiar el registro o reactivar la app. Los textos son discretos. El sistema determina la presentación efectiva.
- La ilustración y la fotografía son arte editorial generado para Ritual. No representan una recomendación ni identifican los envases de una persona.

## Ilustración de los pasos

Al crear o importar un plan, elige Masculina, Femenina o Sin rostro en Perfil local. Si ya tenías una rutina, la primera guía sin preferencia ofrece las tres miniaturas. Puedes cambiarlas en Ajustes → Ilustración de tus pasos. La opción Sin rostro muestra los envases. La selección queda en el registro local cifrado, independiente de las rutinas. No se solicita ni se infiere el género del usuario.

En instalaciones personales de desarrollo, se puede transferir un PNG de confianza a `Library/Application Support/Ritual/guide-import.png` dentro del contenedor privado de la app cerrada. Al iniciar, Ritual guarda el dibujo cifrado, activa Mi avatar en el perfil existente y elimina el PNG temporal. Sin retrato se mantienen las tres opciones originales. El avatar queda fuera del paquete, del repositorio y del JSON exportado. Borrar el registro local también elimina el avatar importado.

## Fotos de productos

En **Mi plan → Mis productos**, abre un paso para fotografiar el envase o elegir una imagen de Fotos. Agrega los datos de la etiqueta si lo deseas y toca Guardar. También puedes abrir la ficha desde el paso activo. Toca la foto para ampliarla. Quitar foto requiere confirmación y Guardar. Los pasos sin foto conservan la ilustración elegida. La evidencia de cierre sigue siendo independiente.

Cada paso tiene un UUID local. Al actualizar registros antiguos, la guía abierta se vincula solo si coinciden la rutina y todos los pasos previstos para ese día, en orden. La ficha se conserva al mover el paso. Cambiar el nombre del paso, eliminarlo o reemplazar el plan desvincula la ficha y conserva el envase en Mi neceser. El JSON de registros incluye los textos privados y excluye los archivos de imagen. No se importan identificadores locales de planes externos.

Las imágenes se vuelven a codificar en JPEG de hasta 1440 píxeles por lado y se cifran en objetos separados de las evidencias. Los cambios de ficha y la limpieza de imágenes se guardan en una misma transacción. La aplicación no interpreta etiquetas ni modifica indicaciones.

Para reutilizar un envase, abre el paso de destino en Mis productos, pulsa **Usar producto guardado**, selecciona la ficha de origen y guarda. Se comparte una referencia al mismo archivo cifrado y se copia el campo de nombre y marca. Las notas y las instrucciones siguen siendo propias de cada paso. Desde la versión 8 el envase es compartido. Al reemplazar la foto se actualizan todos los pasos asociados. El archivo se elimina cuando desaparece su última referencia en el plan y en el neceser.

## Prioridad en Hoy

Cada sesión tiene prioridad visual durante la primera hora desde el inicio, durante 15 minutos desde la última actividad o desde un aviso pospuesto y mientras queden reintentos de esa sesión. Después se destaca la próxima rutina disponible del día. El cambio visual no modifica la ventana de registro, que sigue abierta hasta el siguiente bloque o medianoche. Una rutina sin pasos registrados se muestra como Sin registro. Los avisos locales requieren activación y permiso del sistema. La hora indicada corresponde a una solicitud pendiente confirmada por iOS, sin garantía de presentación en modos de concentración.

## Versión 8 · iPhone

- **Mi plan → Mi neceser** reúne tus envases. Agrega una foto, marca, presentación, apertura, caducidad, fecha de reposición, tienda, precio y fecha de compra. El total en MXN refleja las compras del mes de los envases conservados. Para conservar otra compra crea otro envase. El aviso de reposición se solicita a las 10 de la mañana en la zona del plan con avisos habilitados, sujeto a silencio y capacidad disponible.
- **Mi plan → Mis productos** vincula los pasos con el neceser mediante Usar producto guardado. Al cambiar el nombre o foto del envase se actualizan los pasos vinculados. Las notas siguen siendo independientes. Desvincular conserva el envase hasta eliminarlo explícitamente en Mi neceser. Las fichas anteriores se agrupan únicamente si comparten archivo.
- **Progreso → Mi evolución** permite registrar sensaciones y notas con o sin foto. Elige frente o perfil izquierdo o derecho. Si hay una foto previa del mismo ángulo puedes superponerla en la cámara como referencia. Elige dos fechas del mismo ángulo y mueve el deslizador. Las fotos no se analizan. El diario contiene datos sensibles y su texto se incluye en la exportación privada, las imágenes quedan excluidas.
- **Mi plan → Editar rutinas → Rutina** permite fijar una pausa de 0 a 120 minutos después de cada paso intermedio para futuras sesiones. Puedes añadir una pausa puntual en la guía de hoy. Al completar el paso empieza la cuenta atrás. Se recupera al reabrir, se puede finalizar antes y no confirma el paso siguiente. Las actividades en vivo requieren permiso y dispositivo compatible. La presentación y retirada en segundo plano dependen de iOS.
- Para ver el widget mantén presionada la pantalla de inicio del iPhone, elige Editar → Agregar widget y busca Ritual. Admite tamaño pequeño y mediano. Abre primero la app para generar los horarios. La frecuencia de actualización la administra iOS.

### Inicio anticipado y diario · compilación 9

- Hoy muestra la cuenta regresiva de la siguiente sesión del día. Desde su detalle, Iniciar ahora pide confirmación. Se conserva la hora prevista para el historial y se persiste por separado la hora real de apertura anticipada. Los registros anteriores conservan su avance y su vencimiento. Una pausa vigente debe terminar antes de adelantar otra rutina.
- La sesión adelantada deja de generar avisos ordinarios hoy. Posponer y las pausas explícitas conservan sus propios avisos. Los días siguientes usan el plan original.
- Registrar mi piel abre el diario y Mi neceser enlaza al inventario. Al cerrar una rutina con foto, el guardado adicional en Mi evolución requiere activar el interruptor. Se escriben dos objetos cifrados independientes y el estado en una transacción de SwiftData. Esto permite eliminar cada registro por separado a cambio de usar espacio adicional. La opción se aplica a la captura actual y no importa fotos históricas.

## Coach personal · compilación 11

1. En Hoy toca **Coach**, escribe una meta cotidiana o usa el dictado del teclado. **Guardar idea para después** deja la idea sin programar. **Definir mi primer paso** abre el editor. Elige qué te frena y entre 1 y 10 minutos. **Proponer con IA** ofrece un borrador y una razón. Edítalo o escribe tu propia acción. **Guardar como prioridad** coloca el paso en Hoy.
2. **Empezar** guarda el vencimiento del bloque. El aviso depende de los permisos, la insistencia y el silencio. **Lo hice** registra un avance. **Retomar después** detiene el bloque sin acreditarlo. Con **Repetir cada día** el paso vuelve a estar disponible al cambiar el día en la zona del plan. Para rutinas de varios pasos con horario sigue disponible **Mi plan → Editar rutinas**.
3. En una sesión toca la hoja para ver solo la acción pendiente. **Hoy me cuesta empezar** y **Necesito retomar** abren esa misma guía desde Hoy. Si es una sesión futura, confirma primero el adelanto. Los pasos clínicos conservan su texto y orden.
4. En **Coach → Cerrar mi día** guarda energía, logro y dificultad. En **Progreso → Mi transformación** revisa 7, 30, 60 o 90 días. En **Mi evolución** selecciona ángulo y periodo. Con dos fotos o más puedes generar y reproducir un MP4 local del periodo. Compartir deja una copia fuera del almacenamiento de Ritual.
5. Solo si quieres el aviso **Al llegar a casa**, abre **Ajustes** estando en casa y confirma el guardado de la ubicación. Se necesita el permiso de ubicación precisa durante el uso y avisos habilitados. Al confirmar la llegada en una sesión se sustituyen sus reintentos pendientes. Se puede recuperar el horario desde la misma sesión o borrar el punto en Ajustes. iOS puede demorar la entrega. El aviso geográfico no garantiza hora de expiración mientras la app está cerrada.

### Prueba del modelo sin datos personales

En una Mac compatible con Apple Intelligence activa, ejecuta desde apps/ios

```sh
xcrun swiftc -parse-as-library Ritual/Domain.swift Ritual/ShoppingCore.swift Ritual/ChatLogic.swift Ritual/LocalCoach.swift Tests/CoachCheck.swift -o /tmp/ritual-coach-check
/tmp/ritual-coach-check
```

Las propuestas cambian entre ejecuciones. La prueba de dispositivo usa la variable de lanzamiento RITUAL_COACH_CHECK=1 solo durante el diagnóstico y una meta fija de lectura. No lee ni modifica las metas reales. Sin modelo disponible, el editor muestra la causa y ofrece búsqueda semántica de ejemplos si el modelo de español de Natural Language está instalado. La edición manual funciona sin ambos modelos.

## Lectura y gratitud · compilación 13

En **Hoy → Coach → Rutinas con registro** toca **Lectura** para crear una rutina por libro. Escribe el título, elige el aviso diario y la duración entre 1 y 180 minutos. El aviso **Iniciar** usa la duración guardada. Dentro de la app puedes cambiar los minutos antes de iniciar y se conservarán para la próxima sesión. El vencimiento sobrevive al cierre de la app. Al terminar explica la lectura con cinco palabras distintas como mínimo, pulsa **Pregúntame** y responde con al menos tres palabras distintas sin copiar el resumen. Solo entonces se habilita **Guardar lectura**. La IA recibe únicamente las primeras 1,600 letras o caracteres del resumen. Una pregunta guía identificada sustituye a la generación cuando falla o no está disponible.

**Gratitud** permite elegir el aviso y escribir tres experiencias distintas. Las respuestas se guardan como borrador del día y se validan sin distinguir acentos, mayúsculas, espacios o puntuación. Una rutina completada muestra el historial. Archivar detiene los avisos sin perder el historial. Se puede reactivar en **Rutinas archivadas**.

Para comprobar los avisos, activa notificaciones y elige una hora dos minutos en el futuro fuera del periodo de silencio. Configura un minuto de lectura. Bloquea la pantalla, mantén pulsado el aviso y toca **Iniciar**. Para comprobar el aviso normal, desactiva **Sonar al terminar** antes de esta prueba. Al terminar, **Responder** debe abrir la reflexión. Verifica que ningún aviso muestre el título o las notas. iOS puede retrasar o silenciar avisos. El sistema permite descartarlos. La app sí exige responder para acreditar estas rutinas, incluso sin conexión.

Las rutinas con registro son independientes de las metas simples. No se importan ni convierten automáticamente. La exportación JSON privada incluye lo escrito. No compartas ese archivo sin revisar su contenido.

## Repaso de lectura · compilación 14

Al terminar un libro o capítulo, la IA local selecciona una frase literal de tu resumen y un tipo de pregunta. Ritual comprueba que la frase se encuentre en tu texto y elige una pregunta de comprensión, explicación, aplicación o secuencia. Si no logra comprobarla, muestra una pregunta guía. Si indicas que no entendiste, te ayuda a identificar la parte confusa. Ritual no tiene acceso al texto del libro ni certifica tu comprensión.

Al día siguiente de registrar una lectura, el aviso habitual de ese libro cambia a **Antes de leer, ¿qué recuerdas de ayer?**. No hay un segundo aviso. También puedes tocar el libro desde Hoy o Coach. Las notas están ocultas hasta que escribas tres palabras distintas y elijas **Comparar con mis notas**, o indiques **No logro recordarlo**. **Dame una pista** muestra una palabra de tu propio resumen. Contrasta tu versión con la de ayer y elige cómo te fue para habilitar la lectura de hoy. El repaso queda en el registro original sin contar como otra lectura. Si pasó más de un día, no se exige recuperar sesiones antiguas.

## Sonido de los temporizadores · compilación 15

En **Ajustes → Temporizadores** activa **Sonar al terminar** y acepta el permiso de alarmas del iPhone. También puedes dar permiso al iniciar tu primer temporizador. Para escucharlo, pulsa **Probar alarma en 10 segundos** y bloquea la pantalla. Si denegaste el permiso, toca **Permitir alarmas en el iPhone**.

Las pausas entre pasos, las lecturas y los bloques de enfoque muestran **Alarma programada** cuando iOS acepta la alarma. Puede sonar incluso con Concentración, en silencio y en el horario de descanso. Detén la alarma y vuelve a Ritual para continuar. Si terminaste antes, finaliza la pausa o el bloque en Ritual. Archivar la lectura también cancela su alarma pendiente.

Sin alarmas, comprueba el estado bajo la cuenta atrás. Un aviso normal depende de los permisos de notificaciones y sonido, del horario del plan y de la configuración del iPhone. Los avisos para empezar una rutina o recordar lo leído ayer siguen siendo notificaciones normales.

## Ver el tiempo restante fuera de Ritual · compilación 16

Inicia una lectura, un bloque de enfoque o una pausa. Desliza hacia arriba para ir al inicio del iPhone. En un modelo con Dynamic Island, la lectura se identifica por un libro y el tiempo restante. Mantén pulsada la isla para ampliar el temporizador. En la pantalla de bloqueo, toca la tarjeta para volver a la lectura.

Si iOS te pide permiso para las **Actividades en vivo**, elige **Permitir**. Si Ritual detecta que están desactivadas, ofrece abrir los ajustes del iPhone desde la cuenta atrás. El permiso de alarmas controla el sonido por separado. El widget **Mi día** sigue mostrando el horario de las rutinas.

## Mi día y Diario · compilación 17

- En **Hoy → Añadir** puedes crear una lectura diaria por libro, gratitud, ejercicio, agua, una pausa activa, otro hábito o una meta. Para una rutina con productos, entra en **Mi plan → Editar rutinas**.
- La lectura propone 15 minutos de forma predeterminada. Toca el libro en **Mi día** para empezar o volver a la sesión. Si ya pasó el tiempo, completa la reflexión. Después puedes tocar el libro para ver lo que escribiste en **Diario**.
- Para hábitos sencillos elige la primera hora, cuántas veces al día y el intervalo. Activa los avisos del hábito si los quieres y comprueba el permiso global en Ajustes. Toca **+** en la fila para registrar una vez. Toca el nombre para revisar las horas, deshacer, editar o archivar. Reactiva desde **Mi plan → Hábitos archivados**.
- En **Diario** puedes escribir una nota, registrar tu energía o añadir un logro y una dificultad. Usa las flechas o toca la fecha para consultar otros días. Las lecturas que cruzan medianoche se agrupan en la fecha en que empezaron.

## Memoria, acción, continuidad y creación · compilación 18

- **Hoy → Memoria → Nuevo recuerdo** permite dejar una frase para que Ritual la retome en Hoy en la fecha elegida. Al abrir la tarjeta puedes responder, cerrar la conversación o volver a preguntar. Olvidar elimina el recuerdo y su respuesta. Es un seguimiento dentro de la app, sin notificación externa.
- **Hoy → Un paso** ofrece ayudas según la actividad. «Me distraje» prioriza lo que ya estaba en curso. «Poca energía» prioriza hábitos de registro rápido. Abrir una actividad nunca acredita su cumplimiento.
- En una lectura de más de dos minutos verás una referencia para los primeros dos dentro del tiempo total. Al cerrar puedes anotar dónde continuar. La próxima vez, incluso si pasaron varios días, se ofrece un único repaso pendiente del libro antes de mostrar el marcador. Tocar la lectura terminada en Hoy abre directamente ese registro.
- En **Diario → Retomar esta idea** puedes copiar el texto de la nota del día o el resumen de una lectura visible a un seguimiento o a un guion. Revisa el texto antes de generar. Cada copia se conserva por separado al guardarla. Si quieres borrar todas las copias, revisa también Memoria y Crear.
- **Hoy → Crear** permite elegir un objetivo de 1 a 7 publicaciones en los últimos siete días. El valor inicial es dos. «Ideas según mi actividad» es opcional. Muestra preguntas a partir de conteos locales de lecturas, avances de metas y marcas de hábitos.
- En **Nuevo guion** escribe una idea concreta, la audiencia y el formato. Puedes editar a mano, usar la plantilla o pedir una propuesta a la IA local. Comprueba las afirmaciones y completa cualquier espacio de la plantilla antes de grabar. El botón Copiar guion usa el portapapeles local durante cinco minutos. Salir sin guardar descarta los cambios.
- Vuelve a abrir un borrador para indicar si te sirvió, si lo publicaste y la fecha, si alguien te dijo que lo aplicó y qué cambiar en el próximo. Guarda para actualizar la sugerencia. La opción **Cómo elijo el formato → Reiniciar aprendizaje** conserva borradores y publicaciones. Nada se publica automáticamente. No se consultan estadísticas de redes.
- Los recuerdos y guiones no se incluyen en la exportación JSON. El original de una nota o lectura y su marcador sí pueden aparecer en ese archivo privado. Eliminar el registro local también elimina los datos del estudio.

## Mis redes · compilación 19

En **Crear → Mis redes** selecciona Instagram o TikTok. Si ves **Conexión pendiente**, falta configurar el [servicio de autorización](../social/README.md). Mientras tanto, en Crear abre un guion, activa **Ya lo publiqué**, guarda y usa **Registrar métricas manualmente** en Mis redes. Introduce fecha y hora de publicación, momento de medición y conteos reales.

Cuando se habilite el servicio, autoriza cada red y toca un video para vincularlo al guion publicado. Se consultan videos al conectar y al entrar en Mis redes tras seis horas, o con **Actualizar videos**. Para comparar resultados abre Mis redes entre siete y ocho días después de publicar. Si hay datos comparables de al menos tres guiones por cada uno de dos formatos, el coach podrá sugerir uno al crear un guion. Puedes elegir otro. Desconectar conserva tus guiones y las cifras manuales.

## Estacionamiento de ideas · compilación 20

- En **Hoy → Ideas**, escribe una frase y toca **Guardar y volver**. En una lectura con temporizador o en una sesión de enfoque puedes tocar **Estacionar una idea → Guardar y retomar**. El tiempo sigue corriendo. En **Mi coach**, la opción **Guardar idea para después** usa el mismo lugar.
- En **Hoy → Ideas**, desplázate para ver lo que guardaste. El menú de tres puntos permite editar, definir un primer paso, archivar o eliminar. También puedes abrir **Mi coach → Estacionamiento de ideas** para ver la lista cuando no hay una sesión de enfoque en curso.
- El siguiente domingo en la zona horaria del plan aparece **¿Revisamos tus ideas?** en Hoy. Si te pierdes el domingo, la invitación sigue ahí. Las ideas de versiones anteriores sin un primer paso se pueden revisar desde hoy. En la revisión puedes dejarlas para el próximo domingo, archivarlas o elegir un primer paso. Para recuperar una archivada abre **Archivadas → … → Recuperar idea**.
- **Guardar como prioridad** convierte la idea en una meta de Mi día. Las ideas guardadas y archivadas quedan fuera de la exportación JSON. Las metas activadas siguen las reglas de exportación de las metas. No hay copia en la nube.

## Una prioridad y una forma de volver · compilación 21

1. En **Hoy → Mi semana**, elige una lectura, hábito o meta. La frase de inicio puede ser «después del café». Para una lectura, selecciona también una rutina en **Sin señal** si quieres que Hoy te invite a abrir el libro al terminarla. Puedes elegir **Ahora no**. No se inicia un reloj al cerrar la rutina. Abre el calendario a la derecha para cambiar o quitar la prioridad.
2. En lectura, el anillo muestra el tiempo restante. Los avisos de fin y la actividad en vivo tienen permisos independientes. Revisa **Ajustes → Temporizadores**. Si aparece **Sin sonido programado**, activa la alarma o sigue el enlace a los permisos. Si bloqueas el teléfono, comprueba la tarjeta y toca **Volver a Ritual** en la alarma para retomar.
3. Si te interrumpen, usa **Dejar un marcador y parar**. El tiempo transcurrido aparece en **Diario** como parcial. Al volver puedes leer dos minutos o elegir otra duración. Para cerrar la lectura sigue haciendo falta tu explicación y respuesta. Un repaso anterior pendiente se presenta primero.
4. Abre **Mi semana** y baja para revisar un logro, una dificultad y tus intentos. La prueba de duración es opcional, se limita a un libro y dura siete días. Puedes corregirla, descartarla o conservar el ajuste al terminar. Cambiarla reinicia el periodo de observación. La vista compara el periodo con los siete días anteriores.

### Datos personales

En **Ajustes → Cambiar perfil** puedes dejar tu perfil con una frase de acceso de al menos 12 caracteres y abrir el segundo. Conserva la frase. La app inicia en el último perfil abierto. Si compartes el iPhone cambia de perfil **antes** de prestarlo. Solo el activo recibe avisos. Espera a terminar los temporizadores y avisos de llegada. Borrar datos afecta al perfil abierto.

**Ajustes → Copias y sincronización** crea un archivo cifrado con una clave propia. Elige una ubicación privada en Archivos. Para el primer traslado, en el perfil vacío pulsa **Restaurar copia** y confirma la transferencia. Para volver, exporta en el perfil que acabas de editar y usa **Recibir versión nueva** en el otro. Edita un dispositivo a la vez. Si hay cambios independientes se conservan los originales y se rechaza la actualización. Desvincular impide aplicar futuras versiones de esa cadena al perfil. Elimina los archivos externos por separado.

La copia incluye datos sensibles del plan, registros, reflexiones e ideas. Excluye fotos, avatar personal, ubicación, permisos y conexiones sociales. La acción independiente **Exportar registros** crea JSON sin cifrar y no sirve para restaurar la sesión completa.

Prueba adicional desde apps/ios

```sh
xcrun swiftc -parse-as-library Ritual/Domain.swift Ritual/ShoppingCore.swift Ritual/ChatLogic.swift Ritual/TransferCore.swift Tests/ContinuityCheck.swift -o /tmp/continuity
/tmp/continuity
```

Para ejecutar juntas las pruebas de dominio, contrato, redes y continuidad local, usa `../../scripts/verify-ios.sh`. Con `RITUAL_SIMULATOR_ID` se añade la suite de interfaz. La prueba de permisos denegados exige un simulador desechable recién creado llamado Ritual-Permisos-21 para evitar modificar las preferencias de otro simulador. La prueba de Archivos usa solo un destino local del simulador y datos sintéticos.

### Regreso desde una alarma

Si al terminar la lectura estás en otra app, toca la flecha **Volver a Ritual** del aviso. Debe aparecer **¿Qué leíste?** para el mismo libro. Cuando el aviso sigue sonando y Ritual se abre en una pantalla libre, también intenta recuperar la sesión al tocar la tarjeta. Si estás escribiendo en otro formulario, termina o guarda lo que llevas. La flecha detiene el aviso al recuperar la sesión. La × permite detenerlo sin abrir la pregunta. Para recuperar el libro manualmente, busca la lectura en **Hoy**.

### Pruebas aisladas

- Para recorrer la flecha desde una lectura de un minuto usa un simulador de iOS 26 dedicado cuyo nombre empiece por `Ritual-Alarma-`. Con Xcode y una identidad de desarrollo local disponibles, ejecuta `RITUAL_SIMULATOR_ID="<UUID>" RITUAL_SIGNING_IDENTITY="Apple Development" ../../scripts/verify-ios-alarm.sh`. Si hay varias identidades, usa la correspondiente al proyecto. El flujo sale a Diario y a Inicio, comprueba la reflexión y repite el regreso para enfoque y pausa. El simulador no valida el sonido físico.
- `../../scripts/verify-ios-transfer.sh` crea dos simuladores desechables. Requiere iOS 26.5 e iPhone 17 Pro en Xcode. Permite configurar el identificador del runtime con `RITUAL_RUNTIME`. El script transporta solo archivos de prueba cifrados entre los directorios locales de Archivos, verifica sus bytes y elimina los simuladores al terminar. No usa cuentas ni un servicio en la nube.

### Cuando llega una idea a mitad de la lectura

Toca **Estacionar una idea**. Si termina el tiempo mientras escribes, la hoja permanece abierta. **Guardar y retomar** confirma la captura y te devuelve al reloj o a **¿Qué leíste?**, según corresponda. Guarda antes de cerrar la app por completo.

En **Hoy → Mi semana** puedes comparar cuántas lecturas cerraste con una reflexión antes y durante la prueba. Debajo verás las que usaron los minutos elegidos. Una lectura de cinco minutos durante una prueba de dos aparece únicamente en el total. Cada inicio cuenta una vez. Los registros parciales antiguos sin duración prevista no se asignan a una duración por suposición.

## Por comprar · compilación 25

En un paso activo, toca **Me falta este producto**. También puedes usar la cesta de **Mi neceser**. Elige **Se me agotó** o **Aún no lo compro**. Revisa el campo de búsqueda y toca **Guardar y buscar**. Para guardar sin enviar nada a una tienda, elige **Solo guardar en mi lista**. Ninguna opción acredita el paso de la rutina.

En **Hoy → Por comprar**, abre el producto para retomar los resultados o actualizar la búsqueda. Revisa variante, tamaño y disponibilidad en la tienda. Las existencias corresponden a la consulta indicada. Ritual no compra ni comprueba continuamente el inventario de la tienda.

Con los avisos de Ritual activos, se programa un aviso local diario para toda la lista a las 11 de la mañana en la zona del plan. Si coincide con el horario de silencio personalizado, pasa al final de ese periodo. **Ya lo tengo** retira el pendiente y limpia la fecha de reposición del envase vinculado. **Quitar de la lista** conserva esa fecha. La lista y los resultados se quedan en este perfil y dispositivo. No se incluyen en las exportaciones ni en la transferencia entre dispositivos.

La prueba de interfaz con catálogo real utiliza una consulta genérica en el simulador. Se activa con `TEST_RUNNER_RITUAL_LIVE_SHOP=1` y `-only-testing:RitualUITests/Journey/testCatalogOnline`. Utiliza un simulador de prueba que pueda autorizar los avisos.

## Chat del coach · compilación 26

Abre **Hoy → Hablar con mi coach** o entra desde **Coach**. Puedes dictar con el teclado. En Atajos, busca la acción **Hablar con el coach** de Ritual iOS. Prueba «Oye Siri, hablar con Ritual iOS» y dicta tu mensaje. El atajo lleva la pregunta al chat en primer plano. Las respuestas y las confirmaciones se ven en Ritual. El reconocimiento de la frase depende de la configuración de Siri.

- Prueba «Recuérdame tomar agua cada dos horas de 9 a 19». Puedes ajustar la propuesta con «mejor cada 90 minutos de 9 a 18». Revisa las horas y confirma. En el primer uso acepta los avisos si quieres recibirlos.
- Pide «Recuérdame estirarme cada hora de 9 a 17» o «Recuérdame hacer ejercicio a las 7». Se admiten horarios diarios con hasta 12 avisos por hábito e intervalos de 15 a 720 minutos. El horario sugerido por defecto empieza a las 9 y termina a más tardar a las 19. Hay un máximo de 12 horarios y las horas de silencio se omiten. Para editar manualmente entra en **Hoy → Mi día → tu hábito**.
- Pregunta «¿Ya tomé agua?» o «¿Qué me toca hoy?». Solo se cuentan los registros confirmados. Mantén pulsado un aviso de agua o pausa para registrar la actividad. Si ya existe un registro posterior al aviso, la acción se ignora para evitar duplicados.
- Puedes escribir «Recuerda que leo el libro Senderos de cobre» y después «¿Cómo se llama el libro que te comenté?». El chat conserva los últimos 40 intercambios de ese perfil en el dispositivo. El menú de tres puntos permite borrar la conversación sin borrar los hábitos. Para conversar libremente se usa Apple Intelligence si está disponible. Las consultas de agenda, los comandos compatibles y las búsquedas en el historial funcionan sin el modelo.
