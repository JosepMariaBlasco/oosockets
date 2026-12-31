/* fxtimes.rex [spinners [seconds]]: does a JavaFX window stay alive while Rexx computes?

   - JavaFX calls the Rexx method "handle" of an AnimationTimer for each picture,
     about 60 times a second, on the "JavaFX Application Thread"
   - a Rexx activity changes the text of a label all the time, with
     .FxGuiThread~runLaterLatest(), as the sample javafx_update_GUI-from-non-GUI-thread.rxj
   - spinners more Rexx activities only compute

   The window closes by itself. Shows the pictures per second, the usual and
   the longest time between two of them, and the texts that were set.      */
parse arg spinners seconds .
if spinners = "" then spinners = 4
if seconds = "" then seconds = 5
.local~spinners = spinners
.local~seconds = seconds
.local~stop = .false
signal on syntax
app = BsfCreateRexxProxy(.App~new, , "javafx.application.Application")
app~launch(app~getClass, .nil)
.local~stop = .true
exit
syntax:
  .local~stop = .true
  say ppJavaExceptionChain(condition("object"))
  exit -1

::requires "BSF.CLS"

::class App
::method start
  use arg stage
  stage~setTitle("fxtimes.rex")
  label = .bsf~new("javafx.scene.control.Label", "start")
  root = .bsf~new("javafx.scene.layout.StackPane")
  root~getChildren~add(label)
  stage~setScene(.bsf~new("javafx.scene.Scene", root, box("double", 600), box("double", 100)))
  stage~show
  timer = BsfCreateRexxProxy(.Pictures~new(label), , "javafx.animation.AnimationTimer")
  .local~timer = timer
  do .spinners
    .Worker~new~compute
  end
  .Worker~new~change(label)
  timer~bsf.invoke("start")

::class Pictures
::method init
  expose label began last gaps
  use arg label
  numeric digits 20
  gaps = .array~new
  began = time("F"); last = began

::method handle                 -- JavaFX: now comes the next picture
  expose label began last gaps
  numeric digits 20
  now = time("F")
  gaps~append(now - last)
  last = now
  if now - began < .seconds * 1000000 then return
  .local~stop = .true
  .timer~bsf.invoke("stop")
  gaps = gaps~sortWith(.NumericComparator~new)
  say .spinners "computing:" (gaps~items / .seconds)~format(, 1) "pictures/s; usually" ms(gaps[(gaps~items + 1) % 2]) -
      "ms apart, longest" ms(gaps[gaps~items]) "ms; last text:" label~getText
  bsf.loadClass("javafx.application.Platform")~exit
  return
ms: return (arg(1) / 1000)~format(, 1)

::class Worker
::method compute unguarded
  reply
  do while \.stop
    do 20; nop; end
  end

::method change unguarded
  use arg label
  reply
  do i = 1 while \.stop
    .FxGuiThread~runLaterLatest(label, "setText", "i", "text" i)
  end
