# Living documentation of what `swiftumlbridge state` detects, run as tests by SwiftUMLBridgeSpecs: see Specs/README.md.

Feature: A state machine is an enum property and the code that assigns it
  swiftumlbridge state looks for an enum, a type with a property of that enum, and code of that type that assigns the
  property one of the enum's cases. Each such pair is a candidate, called HostType.EnumType. The enum's cases are
  its states, and the assignments are its transitions. HostType is the type's own name, without any type around it.

  It reads the source without compiling it, so it goes by how the code is written. A candidate's confidence says how
  much of the machine the code spells out.

  Rule: A candidate is an enum, a property of that type, and code that assigns the property

    # The sample in docs/samples/state-machine.
    Scenario: A traffic light
      Given the Swift source:
        """swift
        enum TrafficLightColor {
            case red
            case yellow
            case green
        }

        final class TrafficLight {
            var color: TrafficLightColor = .red

            func advance() {
                switch self.color {
                case .red:
                    self.color = .green
                case .green:
                    self.color = .yellow
                case .yellow:
                    self.color = .red
                }
            }
        }
        """
      Then the candidates are:
        | candidate                      | confidence | note |
        | TrafficLight.TrafficLightColor | high       |      |
      And the candidate TrafficLight.TrafficLightColor has high confidence
      And its states are:
        | state  | initial | final |
        | red    | yes     |       |
        | yellow |         |       |
        | green  |         |       |
      And its transitions are:
        | from   | to     | trigger |
        | red    | green  | advance |
        | green  | yellow | advance |
        | yellow | red    | advance |

    Scenario Outline: The property can be in a <kind>
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        <kind> Job {
            <property>
            <function> {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

      Examples:
        | kind   | property                            | function              |
        | class  | var phase: Phase = .idle            | func start()          |
        | class  | @Published var phase: Phase = .idle | func start()          |
        | struct | var phase: Phase = .idle            | mutating func start() |
        | actor  | var phase: Phase = .idle            | func start()          |

    Scenario: The function can be in an extension of the type
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
        }
        extension Job {
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

    Scenario: Properties of two enums on one type are two candidates
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        enum Link { case offline, online }
        final class Job {
            var phase: Phase = .idle
            var link: Link = .offline
            func start() { phase = .running }
            func connect() { link = .online }
        }
        """
      Then the candidates are:
        | candidate | confidence |
        | Job.Link  | low        |
        | Job.Phase | low        |

    Scenario: Two types with a property of the same enum are two candidates
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Upload {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        final class Download {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        """
      Then the candidates are:
        | candidate      | confidence |
        | Download.Phase | low        |
        | Upload.Phase   | low        |

    Scenario Outline: An enum <with> <is>
      Given the Swift source:
        """swift
        enum <declaration>
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                default: break
                }
            }
        }
        """
      Then <outcome>

      Examples:
        | with                                 | is             | declaration                                   | outcome                                     |
        | with raw values                      | is a candidate | Phase: String { case idle = "Idle", running } | the candidate Job.Phase has high confidence |
        | with an associated value on any case | is ruled out   | Phase { case idle, running, failed(String) }  | there are no candidates                     |

    Scenario Outline: <what> doesn't make a candidate
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            <code>
        }
        """
      Then there are no candidates

      Examples:
        | what                           | code                                                                     |
        | Only reading the property      | func isIdle() -> Bool { phase == .idle }                                 |
        | Assigning another object's     | func restart(_ other: Job) { other.phase = .running }                    |
        | Assigning a value, not a case  | func move(to next: Phase) { phase = next }                               |
        | Assigning it in an initializer | init() { phase = .running }                                              |
        | Assigning a local variable     | func preview() { var next: Phase = .idle; next = .running; print(next) } |

    Scenario Outline: Assigning the property in <place> counts, with <trigger> as the trigger
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        struct JobView: View {
            @State private var phase: Phase = .idle
            <code>
        }
        """
      Then the candidate JobView.Phase has low confidence
      And its transitions are:
        | from | to      | trigger   |
        | *    | running | <trigger> |

      Examples:
        | place                            | trigger   | code                                                                                |
        | a closure in a computed property | body      | var body: some View { Button("Start") { phase = .running } }                        |
        | a closure that a property holds  | start     | lazy var start = { self.phase = .running }                                          |
        | a property observer              | isOn      | @State private var isOn = false { didSet { phase = .running } }                     |
        | a setter                         | isOn      | var isOn: Bool { get { phase == .running } nonmutating set { phase = .running } }   |
        | a subscript                      | subscript | subscript(index: Int) -> Int { get { index } nonmutating set { phase = .running } } |
        | a closure in an initializer      | init      | init(center: Center) { center.onStart { phase = .running } }                        |

    # Such code mostly works out a value to show or return.
    Scenario Outline: A local variable in <place> doesn't make a candidate
      Given the Swift source:
        """swift
        enum Tone { case plain, alert }
        struct Item {
            var isLate = false
            var tone: Tone = .plain
            <code>
        }
        """
      Then there are no candidates

      Examples:
        | place               | code                                                                                             |
        | a computed property | var tint: Tone { var tone = Tone.plain; if isLate { tone = .alert }; return tone }               |
        | a closure           | var body: some View { Row { var tone = tone; if isLate { tone = .alert }; return Text(tone) } }  |

    Scenario: A local variable in a closure counts if it is handed on to the property
      Given the Swift source:
        """swift
        enum Tone { case plain, alert }
        struct ItemView: View {
            @State private var tone: Tone = .plain
            var body: some View {
                Button("Alert") {
                    var tone = tone
                    if isLate { tone = .alert }
                    self.tone = tone
                }
            }
        }
        """
      Then the candidate ItemView.Tone has low confidence
      And its transitions are:
        | from | to    | trigger |
        | *    | alert | body    |

    # The closures of a view's body often say which state they are shown in.
    Scenario: A switch over the property in a SwiftUI body gives the source
      Given the Swift source:
        """swift
        enum Phase { case idle, running, done }
        struct JobView: View {
            @State private var phase: Phase = .idle
            var body: some View {
                switch phase {
                case .idle: Button("Start") { phase = .running }
                case .running: ProgressView().onAppear { finish() }
                case .done: Button("Again") { phase = .idle }
                }
            }
            func finish() { phase = .done }
        }
        """
      Then the candidates are:
        | candidate     | confidence | note                                                                                              |
        | JobView.Phase | high       | The diagram leaves out a transition, as the state it starts from is unknown: to done in finish(). |
      And the candidate JobView.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | body    |
        | done | idle    | body    |

    Scenario: A note names a property that is a trigger without parentheses
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        struct JobView: View {
            @State private var phase: Phase = .idle
            var body: some View { Button("Stop") { phase = .idle } }
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate     | confidence | note                                                                                          |
        | JobView.Phase | high       | The diagram leaves out a transition, as the state it starts from is unknown: to idle in body. |

    Scenario Outline: Assigning a case through <what> counts
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var isReady = true
            var phase: Phase = .idle
            func start() {
                <code>
            }
        }
        """
      Then the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | start   |

      Examples:
        | what                    | code                                                          |
        | a weak self             | Task { [weak self] in self?.phase = .running }                |
        | an unwrapped self       | Task { [weak self] in self!.phase = .running }                |
        | one branch of a value   | phase = isReady ? .running : phase                            |
        | an if that can end      | phase = if isReady { .running } else { fatalError("Not yet") } |

    Scenario Outline: Each case that <what> can give is a transition
      Given the Swift source:
        """swift
        enum Phase { case idle, running, done }
        final class Job {
            var isReady = true
            var isDone = false
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = <value>
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |
        | idle | done    | start   |

      Examples:
        | what                         | value                                                                     |
        | a conditional                | isReady ? .running : .done                                                |
        | a conditional in parentheses | (isReady ? Phase.running : .done)                                         |
        | a conditional in another     | isReady ? .running : isDone ? .done : next()                              |
        | an if expression             | if isReady { .running } else if isDone { .done } else { next() }          |
        | a switch expression          | switch isReady { case true: .running; case false: isDone ? .done : next() } |

    # So a function that only does this gives high confidence, like a switch with an assignment in each case.
    Scenario: A value that a switch over the property gives starts from the case it is given in
      Given the Swift source:
        """swift
        enum Phase { case idle, running, done }
        final class Job {
            var phase: Phase = .idle
            func advance() {
                phase = switch phase {
                case .idle: .running
                case .running: .done
                case .done: phase
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | advance |
        | running | done    | advance |

    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/310
    @undecided
    Scenario Outline: A property whose type is written <type> doesn't make a candidate
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: <type>
            func start() { phase = .running }
        }
        """
      Then there are no candidates

      Examples:
        | type   |
        | Phase? |
        | Phase! |

    Scenario Outline: <what> can be written with the type around it
      Given the Swift source:
        """swift
        enum Flow {
            enum Phase { case idle, running }
            final class Job {
                var phase: <type> = .idle
            }
        }
        extension Flow.Job {
            func start() { phase = <value> }
        }
        """
      Then the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | start   |

      Examples:
        | what              | type       | value              |
        | An extended type  | Phase      | .running           |
        | A property's enum | Flow.Phase | .running           |
        | An assigned case  | Phase      | Flow.Phase.running |

    Scenario: A local variable with the property's name doesn't make a candidate
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func preview() {
                var phase: Phase
                phase = .running
                print(phase)
            }
        }
        """
      Then there are no candidates

    Scenario Outline: A state worked out in a local variable with the property's name counts, as <what>
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                var phase = Phase.idle
                if isReady { phase = .running }
                <after>
            }
        }
        """
      Then the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | start   |

      Examples:
        | what                           | after                               |
        | it is assigned to the property | self.phase = phase                  |
        | it goes there through another  | let next = phase; self.phase = next |
        | it is returned                 | return phase                        |
        | a function is given it         | self.finish(with: phase)            |

    Scenario: A copy that is changed and assigned back is the property
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                var phase = self.phase
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
                self.phase = phase
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

    Scenario: Each type uses the enum declared in it
      Given the Swift source:
        """swift
        final class Upload {
            enum State { case idle, sending }
            var state: State = .idle
            func start() { state = .sending }
        }
        final class Player {
            enum State { case stopped, playing }
            var state: State = .stopped
            func play() { state = .playing }
        }
        """
      Then the candidate Player.State has low confidence
      And its states are:
        | state   | initial | final |
        | stopped | yes     |       |
        | playing |         |       |
      And the candidate Upload.State has low confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | sending |         |       |

    Scenario: An enum that is ruled out isn't replaced by another with the same name
      Given the Swift source:
        """swift
        final class Upload {
            enum State { case idle, sending, failed(String) }
            var state: State = .idle
            func start() { state = .sending }
        }
        final class Player {
            enum State { case stopped, playing }
            var state: State = .stopped
            func play() { state = .playing }
        }
        """
      Then the candidates are:
        | candidate    | confidence |
        | Player.State | low        |

    Scenario Outline: A property's enum can be <what>
      Given the Swift source:
        """swift
        enum State { case idle, running }
        class Player {
            enum State { case stopped, playing }
        }
        final class Radio<inherits> {
            <declares>
            var state: State = .stopped
            func play() { state = .playing }
        }
        """
      Then the candidate Radio.State has low confidence
      And its states are:
        | state   | initial | final |
        | stopped | yes     |       |
        | playing |         |       |

      Examples:
        | what                        | inherits | declares                       |
        | one that a superclass has   | : Player |                                |
        | one that a typealias is for |          | typealias State = Player.State |

    Scenario: A computed property and the one that stores its value are one candidate
      Given the Swift source:
        """swift
        enum Phase { case idle, running, done }
        final class Job {
            private var _phase: Phase = .idle
            var phase: Phase {
                get { lock.withLock { _phase } }
                set { lock.withLock { _phase = newValue } }
            }
            func start() {
                switch phase {
                case .idle: phase = .running
                default: break
                }
            }
            func finish() {
                lock.lock()
                switch _phase {
                case .running: _phase = .done
                default: break
                }
                lock.unlock()
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | start   |
        | running | done    | finish  |

    Scenario: Two properties of the same enum on one type are two candidates, with the property in their names
      Given the Swift source:
        """swift
        enum Phase { case idle, running, done }
        final class Job {
            var upload: Phase = .idle
            var download: Phase = .idle
            func send() {
                switch upload {
                case .idle: upload = .running
                default: break
                }
            }
            func fetch() {
                switch download {
                case .running: download = .done
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase.upload has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
        | done    |         |       |
      And its transitions are:
        | from | to      | trigger |
        | idle | running | send    |
      And the candidate Job.Phase.download has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
        | done    |         | yes   |
      And its transitions are:
        | from    | to   | trigger |
        | running | done | fetch   |

    Scenario: The property is in the name only when it is needed to tell candidates apart
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        enum Mode { case light, dark }
        final class Job {
            var phase: Phase = .idle
            var last: Phase = .idle
            var mode: Mode = .light
            func start() { phase = .running }
            func dim() { mode = .dark }
        }
        """
      Then the candidates are:
        | candidate | confidence |
        | Job.Mode  | low        |
        | Job.Phase | low        |

  Rule: Confidence is high when a switch over the property gives transitions their source, and the type is written

    Scenario: A property with its type written, assigned in a switch over it, gives high confidence
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note |
        | Job.Phase | high       |      |

    Scenario: The same switch gives medium confidence when the type comes from the initial value
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase = Phase.idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                         |
        | Job.Phase | medium     | Enum type inferred from initializer; no explicit annotation. |
      And the candidate Job.Phase has medium confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

    Scenario: Assignments outside a switch over the property give low confidence
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                                                                                                                     |
        | Job.Phase | low        | No assignment to phase has a known source, usually because none is in a switch over it. The diagram leaves out idle, as none of its transitions uses it. |
      And the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | start   |

    Scenario Outline: <what> gives low confidence too
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var isReady = true
            <property>
            func start() {
                <code>
            }
        }
        """
      Then the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | start   |

      Examples:
        | what                           | property                                          | code                                                                       |
        | A switch over something else   | var phase: Phase = .idle                          | switch isReady { case true: phase = .running; case false: break }          |
        | An if that tests the property  | var phase: Phase = .idle                          | if phase == .idle { phase = .running }                                     |
        | No switch and an inferred type | var phase = Phase.idle                            | phase = .running                                                           |
        | A switch over another property | var phase: Phase = .idle; var last: Phase = .idle | switch last { case .idle: phase = .running; default: break }               |
        | An assignment after the switch | var phase: Phase = .idle                          | switch phase { case .idle: break; case .running: break }; phase = .running |
        | The same assignment twice      | var phase: Phase = .idle                          | if isReady { phase = .running } else { phase = .running }                  |

    # There is a switch over the property, but default doesn't say which cases it stands for.
    Scenario: An assignment in the switch's default gives low confidence
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .running: break
                default: phase = .running
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                                                                                                                     |
        | Job.Phase | low        | No assignment to phase has a known source, usually because none is in a switch over it. The diagram leaves out idle, as none of its transitions uses it. |
      And the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | start   |

    # A diagram is made of arrows, so a case that has none isn't in it. A note says so. In the low-confidence scenarios
    # above, idle isn't either, as the arrows start at an unknown state.
    Scenario: A case in no transition gets a note, and doesn't lower the confidence
      Given the Swift source:
        """swift
        enum Phase { case idle, running, paused }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                default: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                               |
        | Job.Phase | high       | The diagram leaves out paused, as none of its transitions uses it. |
      And the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
        | paused  |         |       |

    # The start marker's arrow points at it.
    Scenario: The initial state is in the diagram even if no transition uses it
      Given the Swift source:
        """swift
        enum Phase { case idle, running, paused }
        final class Job {
            var phase: Phase = .idle
            func pause() {
                switch phase {
                case .running: phase = .paused
                default: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note |
        | Job.Phase | high       |      |

  Rule: A transition goes from the switch's case to the case assigned, and its trigger is the function or property it is in

    Scenario: A where clause is the transition's guard, on one line
      Given the Swift source:
        """swift
        enum Phase { case idle, retrying, running }
        final class Job {
            var phase: Phase = .idle
            var retryCount = 0
            func start() {
                switch phase {
                case .idle where retryCount > 0
                    && retryCount < 5: phase = .retrying
                case .idle: phase = .running
                case .retrying where retryCount > 5: phase = .running
                case .retrying: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from     | to       | trigger | guard                            |
        | idle     | retrying | start   | retryCount > 0 && retryCount < 5 |
        | idle     | running  | start   |                                  |
        | retrying | running  | start   | retryCount > 5                   |
        | retrying | running  | start   |                                  |

    Scenario: The trigger is the innermost function
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                func run() { phase = .running }
                run()
            }
        }
        """
      Then the candidate Job.Phase has low confidence
      And its transitions are:
        | from | to      | trigger |
        | *    | running | run     |

    Scenario Outline: The source is known <where>
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            var last: Phase = .idle
            var isReady = true
            func start() {
                switch <outer> {
                case .idle:
                    switch <inner> {
                    case <label>: phase = .running
                    default: break
                    }
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

      Examples:
        | where                                        | outer | inner   | label |
        | in a switch over the property inside another | last  | phase   | .idle |
        | in a switch over a Bool inside a case        | phase | isReady | true  |

    Scenario: The source is known in a switch over another enum inside a case
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        enum Event { case start, stop }
        final class Job {
            var phase: Phase = .idle
            func handle(_ event: Event) {
                switch phase {
                case .idle:
                    switch event {
                    case .start: phase = .running
                    case .stop: break
                    }
                case .running:
                    break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | handle  |

    Scenario: Each assignment in a case is a transition, and a repeated one is one transition
      Given the Swift source:
        """swift
        enum Phase { case idle, running, failed }
        final class Job {
            var phase: Phase = .idle
            var isReady = true
            func start() {
                switch phase {
                case .idle:
                    if isReady {
                        phase = .running
                    } else {
                        phase = .failed
                    }
                case .failed:
                    if isReady {
                        print("again")
                        phase = .running
                    } else {
                        phase = .running
                    }
                case .running:
                    break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from   | to      | trigger |
        | idle   | running | start   |
        | idle   | failed  | start   |
        | failed | running | start   |

    # Once one assignment has a source, those without one are left out, and a note says which. Done isn't final, as reset
    # may leave it.
    Scenario: Assignments with no known source are left out, with a note, when another has one
      Given the Swift source:
        """swift
        enum Phase { case idle, running, done }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                case .idle: phase = .done
                default: phase = .running
                }
            }
            func reset() { phase = .idle }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                                                                                                                                                         |
        | Job.Phase | high       | The diagram leaves out 2 transitions, as the state they start from is unknown: to running in step(), to idle in reset(). The diagram leaves out running, as none of its transitions uses it. |
      And the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
        | done    |         |       |
      And its transitions are:
        | from | to   | trigger |
        | idle | done | step    |

    Scenario: A switch case that lists several cases is a transition from each, with its own guard
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, failed, running }
        final class Job {
            var phase: Phase = .idle
            var isReady = true
            func start() {
                switch phase {
                case .idle, .paused, .failed where isReady: phase = .running
                case .failed, .running: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from   | to      | trigger | guard   |
        | idle   | running | start   |         |
        | paused | running | start   |         |
        | failed | running | start   | isReady |

    Scenario: A switch case that falls through to the next is a source of its transitions too
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, running, done }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                case .idle:
                    print("first start")
                    fallthrough
                case .paused:
                    phase = .running
                case .running:
                    phase = .done
                case .done:
                    break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | step    |
        | paused  | running | step    |
        | running | done    | step    |

    # default stands for other cases too, so its transitions have no known source, and are left out as any such are.
    Scenario: Falling through reaches only the next case of the same switch, and not default
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, running, done }
        enum Event { case start, resume }
        final class Job {
            var phase: Phase = .idle
            func handle(_ event: Event) {
                switch phase {
                case .idle:
                    switch event {
                    case .start: fallthrough
                    case .resume: phase = .running
                    }
                case .paused:
                    phase = .done
                case .running:
                    fallthrough
                default:
                    phase = .idle
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from   | to      | trigger |
        | idle   | running | handle  |
        | paused | done    | handle  |

    Scenario: A switch over the property inside another over it gives the source
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle, .paused:
                    switch phase {
                    case .paused: phase = .running
                    default: phase = .paused
                    }
                case .running: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from   | to      | trigger |
        | paused | running | start   |
        | idle   | paused  | start   |

    Scenario: An assignment after another in the same case starts from the state assigned
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    phase = .loading
                    if await fetch() {
                        phase = .done
                    } else {
                        phase = .failed
                    }
                default:
                    break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | loading | done    | load    |
        | loading | failed  | load    |

    Scenario: So does one in a switch over something else
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    phase = .loading
                    switch await fetch() {
                    case .success: phase = .done
                    case .failure: phase = .failed
                    }
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | loading | done    | load    |
        | loading | failed  | load    |

    Scenario: One after an if starts from wherever its branches end
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    if cached {
                        phase = .loading
                    } else if offline {
                        phase = .failed
                        return
                    }
                    phase = .done
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | idle    | failed  | load    |
        | loading | done    | load    |
        | idle    | done    | load    |

    Scenario: One in a catch starts from where an error was thrown
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    do {
                        phase = .loading
                        try await fetch()
                        phase = .done
                    } catch {
                        phase = .failed
                    }
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | loading | done    | load    |
        | loading | failed  | load    |

    Scenario: One in a loop also starts from where the loop left off
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    while await hasNext() {
                        phase = .loading
                        await fetch()
                        phase = .done
                    }
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | loading | done    | load    |
        | done    | loading | load    |

    Scenario: One in a closure starts from the state where the closure is written
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() {
                switch phase {
                case .idle:
                    phase = .loading
                    fetch { phase = .done }
                    log()
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | loading | done    | load    |

    Scenario: Falling through carries the state assigned
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    phase = .loading
                    fallthrough
                case .loading:
                    phase = .done
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | loading | load    |
        | loading | done    | load    |

    Scenario: A value that is not a written case leaves the state unknown on its path only
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    if let saved { phase = saved }
                    phase = .loading
                case .loading:
                    phase = await next()
                    phase = .failed
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | loading | load    |

    Scenario: A value that is thrown instead is not assigned
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .loading:
                    do {
                        phase = try await next()
                    } catch {
                        phase = .failed
                    }
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to     | trigger |
        | loading | failed | load    |

    Scenario: A nested switch that only reads the property leaves its state as it was
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, done, failed }
        final class Job {
            var phase: Phase = .idle
            func load() async {
                switch phase {
                case .idle:
                    switch phase {
                    case .idle: log("start")
                    case .loading, .done, .failed: log("again")
                    }
                    phase = .loading
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | loading | load    |

    # The property and the enum may be declared anywhere in the file.
    Scenario Outline: A case can be written with its enum's name in <place>
      Given the Swift source:
        """swift
        final class Job {
            func start() {
                switch phase {
                case <source>: phase = <destination>
                default: break
                }
            }
            var phase: Phase = .idle
            enum Phase { case idle, running }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

      Examples:
        | place                         | source          | destination       |
        | the assignment                | .idle           | Phase.running     |
        | the switch                    | Phase.idle      | .running          |
        | both, with the type around it | Self.Phase.idle | Job.Phase.running |

    # The value may be any case, and Swift reads a static property only when the code runs.
    Scenario Outline: <value> isn't a written case, so assigning it is no transition
      Given the Swift source:
        """swift
        enum Phase {
            case idle, running
            static let start = Phase.idle
        }
        final class Job {
            func copy(other: Job) {
                switch phase {
                case .idle: phase = <value>
                case .running: phase = .idle
                }
            }
            var phase: Phase = .idle
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to   | trigger |
        | running | idle | copy    |

      Examples:
        | value                                  |
        | other.phase                            |
        | Defaults.running                       |
        | Phase.start                            |
        | last ?? .running                       |
        | isReady ? next() : last ?? .running    |

    Scenario Outline: The case in the condition of <value> isn't assigned
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            func copy(last: Phase) {
                switch phase {
                case .idle: phase = <value>
                case .running: phase = .idle
                }
            }
            var phase: Phase = .idle
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to   | trigger |
        | idle    | idle | copy    |
        | running | idle | copy    |

      Examples:
        | value                                  |
        | .running == last ? .idle : next()      |
        | Phase.running == last ? .idle : next() |

  Rule: The case the property is declared with is the initial state, and a case named as an end can be a final one

    Scenario Outline: A case called <name> that a transition reaches and none leaves is final
      Given the Swift source:
        """swift
        enum Phase { case idle, <name> }
        final class Job {
            var phase: Phase = .idle
            func finish() {
                switch phase {
                case .idle: phase = .<name>
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state  | initial | final |
        | idle   | yes     |       |
        | <name> |         | yes   |

      Examples:
        | name       |
        | done       |
        | finished   |
        | completed  |
        | terminated |
        | error      |
        | DONE       |

    Scenario: A case with another name isn't final, nor is one that a transition leaves or none reaches
      Given the Swift source:
        """swift
        enum Phase { case idle, failed, done, error }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                case .idle: phase = .done
                case .done: phase = .failed
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state  | initial | final |
        | idle   | yes     |       |
        | failed |         |       |
        | done   |         |       |
        | error  |         |       |

    # Today error is final, though load may leave it: its transition is drawn from the start marker, as its source isn't known.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/383
    @wip
    Scenario: A case isn't final when a transition whose source isn't known may leave it
      Given the Swift source:
        """swift
        enum Phase { case idle, loading, error }
        final class Job {
            var phase: Phase = .idle
            func load() { phase = .loading }
            func fail() { phase = .error }
        }
        """
      Then the candidate Job.Phase has low confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | loading |         |       |
        | error   |         |       |

    Scenario: A transition from a final state to itself doesn't leave it
      Given the Swift source:
        """swift
        enum Phase { case idle, error }
        final class Job {
            var phase: Phase = .idle
            func fail() {
                switch phase {
                case .idle, .error: phase = .error
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state | initial | final |
        | idle  | yes     |       |
        | error |         | yes   |
      And its transitions are:
        | from  | to    | trigger |
        | idle  | error | fail    |
        | error | error | fail    |

    Scenario Outline: A property declared as `<declaration>` starts as running
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            <declaration>
            func stop() {
                switch phase {
                case .running: phase = .idle
                case .idle: break
                }
            }
        }
        """
      Then the candidate Job.Phase has <confidence> confidence
      And its states are:
        | state   | initial | final |
        | idle    |         |       |
        | running | yes     |       |

      Examples:
        | declaration                      | confidence |
        | var phase: Phase = .running      | high       |
        | var phase: Phase = Phase.running | high       |
        | var phase = Phase.running        | medium     |

    # What an initializer sets, or a constant or function gives, isn't read. An enum's first case is mostly the one to
    # start in.
    Scenario Outline: The first case is initial when none can be read, as in `<declaration>`
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            <declaration>
            init() { phase = .running }
            func stop() {
                switch phase {
                case .running: phase = .idle
                case .idle: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |

      Examples:
        | declaration                  |
        | var phase: Phase             |
        | var phase: Phase = .standard |
        | var phase: Phase = saved()   |

    # That is the one its getter reads and its setter assigns, so not target.
    Scenario: A computed property starts as the one that stores its value
      Given the Swift source:
        """swift
        enum Phase { case idle, running }
        final class Job {
            private var _phase: Phase = .running
            private let target: Phase = .idle
            var phase: Phase {
                get { lock.withLock { isCancelled ? target : _phase } }
                set { lock.withLock { _phase = newValue } }
            }
            func stop() {
                switch phase {
                case .running: phase = .idle
                case .idle: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    |         |       |
        | running | yes     |       |

  Rule: Cases and assignments inside #if are read in every clause

    # The diagram has an arrow from the start marker to each.
    Scenario: A property that starts as another case in another clause has an initial state for each
      Given the Swift source:
        """swift
        enum Phase { case idle, running, paused }
        final class Job {
            #if DEBUG
            var phase: Phase = .paused
            #else
            var phase: Phase = .running
            #endif
            func stop() {
                switch phase {
                case .running, .paused: phase = .idle
                case .idle: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    |         |       |
        | running | yes     |       |
        | paused  | yes     |       |

    Scenario: A case and an assignment in any clause count, and one in several clauses counts once
      Given the Swift source:
        """swift
        enum Phase {
            case idle, running
            #if DEBUG
            case paused
            #else
            case paused
            #endif
        }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                case .idle:
                    #if DEBUG
                    phase = .paused
                    #else
                    phase = .running
                    #endif
                case .running:
                    #if DEBUG
                    print("stopping")
                    phase = .idle
                    #else
                    phase = .idle
                    #endif
                default:
                    break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
        | paused  |         |       |
      And its transitions are:
        | from    | to      | trigger |
        | idle    | paused  | step    |
        | idle    | running | step    |
        | running | idle    | step    |

    Scenario: Falling through skips the other clauses
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, running, done }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                #if DEBUG
                case .idle: fallthrough
                #else
                case .paused: phase = .done
                #endif
                case .running: phase = .paused
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to     | trigger |
        | paused  | done   | step    |
        | idle    | paused | step    |
        | running | paused | step    |

    Scenario: Falling through reaches the first case of every clause
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, running, done }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                case .idle: fallthrough
                #if DEBUG
                case .paused: phase = .running
                #else
                case .running: phase = .done
                #endif
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | step    |
        | paused  | running | step    |
        | idle    | done    | step    |
        | running | done    | step    |

    Scenario: Falling through an #if with no #else reaches the case after it too
      Given the Swift source:
        """swift
        enum Phase { case idle, paused, running, done }
        final class Job {
            var phase: Phase = .idle
            func step() {
                switch phase {
                case .idle: fallthrough
                #if DEBUG
                case .paused: phase = .running
                #endif
                case .running: phase = .done
                default: break
                }
            }
        }
        """
      Then the candidate Job.Phase has high confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | step    |
        | paused  | running | step    |
        | idle    | done    | step    |
        | running | done    | step    |

    Scenario: An associated value in any clause rules the enum out
      Given the Swift source:
        """swift
        enum Phase {
            case idle, running
            #if DEBUG
            case failed(String)
            #endif
        }
        final class Job {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        """
      Then there are no candidates

    Scenario: An associated value in one of the enums that the clauses declare rules it out
      Given the Swift source:
        """swift
        #if DEBUG
        enum Phase { case idle, running, failed(String) }
        #else
        enum Phase { case idle, running }
        #endif
        final class Job {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        """
      Then there are no candidates

  Rule: A type that is declared in several files, as for several platforms, is one candidate

    Scenario: One property written in two files is one candidate, with the lower confidence
      Given the Swift file "Mac.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      And the Swift file "Phone.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase = Phase.idle
            func toggle() {
                switch phase {
                case .idle: phase = .running
                case .running: phase = .idle
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                         |
        | Job.Phase | medium     | Enum type inferred from initializer; no explicit annotation. |
      And the candidate Job.Phase has medium confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | start   |
        | idle    | running | toggle  |
        | running | idle    | toggle  |

    Scenario: What is the same in several files counts once
      Given the Swift file "Mac.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase = Phase.idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      And the Swift file "Pad.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase = Phase.idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      And the Swift file "Phone.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func stop() {
                switch phase {
                case .idle: break
                case .running: phase = .idle
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                         |
        | Job.Phase | medium     | Enum type inferred from initializer; no explicit annotation. |
      And the candidate Job.Phase has medium confidence
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | start   |
        | running | idle    | stop    |

    Scenario: Types with the same name in different types are candidates of their own, with their whole name
      Given the Swift file "Login.swift":
        """swift
        struct LoginView {
            final class Model {
                enum State { case idle, sending }
                var state: State = .idle
                func send() {
                    switch state {
                    case .idle: state = .sending
                    case .sending: break
                    }
                }
            }
        }
        """
      And the Swift file "Player.swift":
        """swift
        struct PlayerView {
            final class Model {
                enum State { case stopped, playing }
                var state: State = .stopped
                func play() {
                    switch state {
                    case .stopped: state = .playing
                    case .playing: break
                    }
                }
            }
        }
        """
      Then the candidates are:
        | candidate              | confidence |
        | LoginView.Model.State  | high       |
        | PlayerView.Model.State | high       |
      And the candidate LoginView.Model.State has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | sending |         |       |
      And its transitions are:
        | from | to      | trigger |
        | idle | sending | send    |
      And the candidate PlayerView.Model.State has high confidence
      And its states are:
        | state   | initial | final |
        | stopped | yes     |       |
        | playing |         |       |
      And its transitions are:
        | from    | to      | trigger |
        | stopped | playing | play    |

    Scenario: One type whose enum isn't the same in every file has all of its cases, and a note
      Given the Swift file "Mac.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      And the Swift file "Phone.swift":
        """swift
        enum Phase { case idle, running, done }
        final class Job {
            var phase: Phase = .idle
            func finish() {
                switch phase {
                case .running: phase = .done
                default: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                          |
        | Job.Phase | high       | Phase has different cases in different places; they are read as one enum. |
      And the candidate Job.Phase has high confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
        | done    |         | yes   |
      And its transitions are:
        | from    | to      | trigger |
        | idle    | running | start   |
        | running | done    | finish  |

  Rule: An enum, a property and the code that assigns it are matched across files

    Scenario: An enum in another file than the property
      Given the Swift file "Phase.swift":
        """swift
        enum Phase { case idle, running }
        """
      And the Swift file "Job.swift":
        """swift
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note |
        | Job.Phase | high       |      |
      And the candidate Job.Phase has high confidence
      And its transitions are:
        | from | to      | trigger |
        | idle | running | start   |

    Scenario: An enum, a property and a function in a file each
      Given the Swift file "Job.swift":
        """swift
        final class Job {
            var phase = Phase.running
        }
        """
      And the Swift file "Job+Phase.swift":
        """swift
        extension Job {
            enum Phase { case idle, running }
        }
        """
      And the Swift file "Job+Stop.swift":
        """swift
        extension Job {
            func stop() {
                switch phase {
                case .running: phase = .idle
                case .idle: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                         |
        | Job.Phase | medium     | Enum type inferred from initializer; no explicit annotation. |
      And the candidate Job.Phase has medium confidence
      And its states are:
        | state   | initial | final |
        | idle    |         |       |
        | running | yes     |       |
      And its transitions are:
        | from    | to   | trigger |
        | running | idle | stop    |

    # So reset doesn't lower the confidence, as it wouldn't in Job.swift.
    Scenario: A type and its extensions are read as if they were in one file
      Given the Swift file "Job.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() {
                switch phase {
                case .idle: phase = .running
                case .running: break
                }
            }
        }
        """
      And the Swift file "Job+Reset.swift":
        """swift
        extension Job {
            func reset() { phase = .idle }
        }
        """
      Then the candidates are:
        | candidate | confidence | note                                                                                                       |
        | Job.Phase | high       | The diagram leaves out a transition, as the state it starts from is unknown: to idle in reset(). |

    Scenario: A private view with an enum in another file
      Given the Swift file "LoadPhase.swift":
        """swift
        enum LoadPhase { case idle, loading }
        """
      And the Swift file "Screen.swift":
        """swift
        private struct Row: View {
            @State private var phase: LoadPhase = .idle
            var body: some View { Button("Load") { load() } }
            private func load() {
                switch phase {
                case .idle: phase = .loading
                case .loading: break
                }
            }
        }
        """
      Then the candidates are:
        | candidate     | confidence | note |
        | Row.LoadPhase | high       |      |

    Scenario: A private enum isn't seen from other files
      Given the Swift file "Phase.swift":
        """swift
        private enum Phase { case idle, running }
        """
      And the Swift file "Job.swift":
        """swift
        final class Job {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        """
      Then there are no candidates

    Scenario: A file's own enum is meant before one of another file
      Given the Swift file "Job.swift":
        """swift
        enum Phase { case idle, running }
        final class Job {
            var phase: Phase = .idle
            func start() { phase = .running }
        }
        """
      And the Swift file "Phase.swift":
        """swift
        enum Phase { case off, on }
        """
      Then the candidate Job.Phase has low confidence
      And its states are:
        | state   | initial | final |
        | idle    | yes     |       |
        | running |         |       |
