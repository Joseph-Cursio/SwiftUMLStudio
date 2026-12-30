# Living documentation of the steps `swiftumlbridge activity` draws, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: An activity diagram draws the ways through a method
  swiftumlbridge activity --entry Type.method draws the steps of one method, and an arrow from each to the next. Where
  the way divides, each arrow says when it is taken.

  The tables list every arrow, by what the steps say. A place where branches meet again has nothing to say, so the
  tables leave it out: what comes before it goes to what comes after.

  Rule: Steps follow each other in the order of the source

    Scenario: Three calls are three steps, in order
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                check()
                charge()
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from     | to       |
        | start    | check()  |
        | check()  | charge() |
        | charge() | send()   |
        | send()   | end      |

  Rule: A condition has an arrow for each way

    Scenario: if, else if and else each have a way, and meet again after
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                if isPaid {
                    send()
                } else if isLate {
                    remind()
                } else {
                    wait()
                }
                log()
            }
        }
        """
      Then the ways through Order.place are:
        | from     | to       | when  |
        | start    | isPaid   |       |
        | isPaid   | send()   | true  |
        | isPaid   | isLate   | false |
        | send()   | log()    |       |
        | isLate   | remind() | true  |
        | isLate   | wait()   | false |
        | remind() | log()    |       |
        | wait()   | log()    |       |
        | log()    | end      |       |

    Scenario: A guard that returns ends the method there
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                guard isPaid else { return }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from   | to     | when  |
        | start  | isPaid |       |
        | isPaid | return | false |
        | isPaid | send() |       |
        | return | end    |       |
        | send() | end    |       |

    Scenario: A switch has an arrow for each case
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                switch state {
                case .new, .late: charge()
                case .paid: send()
                default: log()
                }
            }
        }
        """
      Then the ways through Order.place are:
        | from         | to           | when        |
        | start        | switch state |             |
        | switch state | charge()     | .new, .late |
        | switch state | send()       | .paid       |
        | switch state | log()        | default     |
        | charge()     | end          |             |
        | send()       | end          |             |
        | log()        | end          |             |

    Scenario: An #if has an arrow for each clause
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                #if DEBUG
                log()
                #else
                send()
                #endif
            }
        }
        """
      Then the ways through Order.place are:
        | from   | to     | when      |
        | start  | #if    |           |
        | #if    | log()  | #if DEBUG |
        | #if    | send() | #else     |
        | log()  | end    |           |
        | send() | end    |           |

    # Nothing leads to the place where the branches would meet, but it is drawn, with an arrow to the end.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/368
    @undecided
    Scenario: When every branch returns, an empty diamond is left over
      Given the Swift source:
        """swift
        struct Order {
            func place() -> Int {
                if isPaid { return 1 } else { return 2 }
            }
        }
        """
      Then the ways through Order.place are:
        | from     | to       | when  |
        | start    | isPaid   |       |
        | isPaid   | return 1 | true  |
        | isPaid   | return 2 | false |
        |          | end      |       |
        | return 1 | end      |       |
        | return 2 | end      |       |

  Rule: A loop goes back to where it began

    Scenario Outline: What `<loop>` holds goes back to the loop
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                <loop> { pack() }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from   | to     | when   |
        | start  | <loop> |        |
        | <loop> | pack() | <when> |
        | <loop> | send() |        |
        | pack() | <loop> |        |
        | send() | end    |        |

      Examples:
        | loop              | when    |
        | for item in items | iterate |
        | while isOpen      | true    |

    Scenario: A repeat runs once before its condition is looked at
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                repeat { pack() } while isOpen
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from         | to           | when |
        | start        | pack()       |      |
        | while isOpen | pack()       | true |
        | while isOpen | send()       |      |
        | pack()       | while isOpen |      |
        | send()       | end          |      |

    # Today break and continue are steps like any other, so the diagram says that the item is packed after all. After
    # `guard … else { continue }` it says that the whole method ends.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/367
    @wip
    Scenario: break leaves the loop
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                for item in items {
                    if isFull { break }
                    pack()
                }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from              | to                | when    |
        | start             | for item in items |         |
        | for item in items | isFull            | iterate |
        | for item in items | send()            |         |
        | isFull            | break             | true    |
        | isFull            | pack()            | false   |
        | break             | send()            |         |
        | pack()            | for item in items |         |
        | send()            | end               |         |

    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/367
    @wip
    Scenario: continue goes on with the next item
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                for item in items {
                    guard isHere else { continue }
                    pack()
                }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from              | to                | when    |
        | start             | for item in items |         |
        | for item in items | isHere            | iterate |
        | for item in items | send()            |         |
        | isHere            | continue          | false   |
        | isHere            | pack()            |         |
        | continue          | for item in items |         |
        | pack()            | for item in items |         |
        | send()            | end               |         |

    # Today the condition isn't in the diagram, which reads as if every item is packed.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/368
    @undecided
    Scenario: The where clause of a loop is left out
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                for item in items where item.isHere { pack() }
            }
        }
        """
      Then the ways through Order.place are:
        | from              | to                | when    |
        | start             | for item in items |         |
        | for item in items | pack()            | iterate |
        | for item in items | end               |         |
        | pack()            | for item in items |         |

  Rule: An error goes to the catch

    Scenario: A do has an arrow for each way out
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                do {
                    try charge()
                } catch {
                    log()
                }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from     | to       | when    |
        | start    | try      |         |
        | try      | charge() | success |
        | try      | log()    | catch   |
        | charge() | send()   |         |
        | log()    | send()   |         |
        | send()   | end      |         |

    # Today the error leaves the method, though the catch takes it. The sample in docs/samples/activity-diagram has it.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/367
    @wip
    Scenario: A throw in a do goes to its catch
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                do {
                    try charge()
                    throw Refused()
                } catch {
                    log()
                }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from            | to              | when    |
        | start           | try             |         |
        | try             | charge()        | success |
        | try             | log()           | catch   |
        | charge()        | throw Refused() |         |
        | throw Refused() | log()           |         |
        | log()           | send()          |         |
        | send()          | end             |         |

  Rule: What runs at the same time has a fork and a join

    Scenario: The tasks of a group are drawn side by side
      Given the Swift source:
        """swift
        struct Order {
            func place() async {
                await withTaskGroup(of: Void.self) { group in
                    group.addTask { charge() }
                    group.addTask { pack() }
                }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from     | to       |
        | start    | fork     |
        | fork     | charge() |
        | fork     | pack()   |
        | join     | send()   |
        | charge() | join     |
        | pack()   | join     |
        | send()   | end      |

    # Today each has a fork and a join of its own, one after the other, and neither says what it calls. Each step also says
    # `await` once too often: https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/364
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/369
    @wip
    Scenario: Two async lets run at the same time
      Given the Swift source:
        """swift
        struct Order {
            func place() async {
                async let price = charge()
                async let box = pack()
                await send(price, box)
            }
        }
        """
      Then the ways through Order.place are:
        | from                       | to                         |
        | start                      | fork                       |
        | fork                       | async let price = charge() |
        | fork                       | async let box = pack()     |
        | join                       | await send(price, box)     |
        | async let price = charge() | join                       |
        | async let box = pack()     | join                       |
        | await send(price, box)     | end                        |

  Rule: What a defer does is drawn where it is written, not where it runs

    # close() runs last, and a sequence diagram draws it last. Should it be a step before each way out, or a note?
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/368
    @undecided
    Scenario: A defer at the top is drawn first
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                defer { close() }
                send()
            }
        }
        """
      Then the ways through Order.place are:
        | from              | to                |
        | start             | defer { close() } |
        | defer { close() } | send()            |
        | send()            | end               |
