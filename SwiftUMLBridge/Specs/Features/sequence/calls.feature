# Living documentation of the calls `swiftumlbridge sequence` draws, run as tests by SwiftUMLBridgeSpecs:
# see Specs/README.md.

Feature: A sequence diagram draws the calls that a method makes
  swiftumlbridge sequence --entry Type.method draws the calls in a method, then those in the methods that it calls, and
  so on. The source isn't compiled, so which type a call goes to is told from how the call is written, and from what the
  source declares.

  The tables list every call. "to" is the type that the call goes to, or ? if that can't be told. The diagram then has a
  note, "Unresolved", beside the type that makes the call, and no arrow.

  Rule: A call goes to the type that the source tells

    Scenario: A call to self, with or without its name, goes to the same type
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                validate()
                self.charge()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       |
        | Order | Order | validate() |
        | Order | Order | charge()   |

    # The type doesn't have to be in the source.
    Scenario: A call to a type goes to that type
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                Mailer.send()
                Box<Order>.pack()
                Store.Shelf.restock()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to          | call      |
        | Order | Mailer      | send()    |
        | Order | Box         | pack()    |
        | Order | Store.Shelf | restock() |

    Scenario: A typealias stands for its type
      Given the Swift source:
        """swift
        struct Mailer {}
        typealias Post = Mailer
        struct Order {
            func place() { Post.send() }
        }
        """
      Then the calls from Order.place are:
        | from  | to     | call   |
        | Order | Mailer | send() |

    Scenario: A call to a variable or an own property isn't resolved, even if the source says what its type is
      Given the Swift source:
        """swift
        struct Mailer { func send() {} }
        struct Order {
            let mailer: Mailer
            var backup: Mailer?
            func place(with other: Mailer) {
                mailer.send()
                self.mailer.send()
                backup?.send()
                other.send()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to | call   |
        | Order | ?  | send() |
        | Order | ?  | send() |
        | Order | ?  | send() |
        | Order | ?  | send() |

    Scenario: A call to the result of another expression isn't resolved
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                items[0].pack()
                total().rounded()
                super.log()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call      |
        | Order | ?     | pack()    |
        | Order | Order | total()   |
        | Order | ?     | rounded() |
        | Order | ?     | log()     |

    Scenario: A call to the result of a type's method isn't resolved either
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                Store.make().save()
                Store.all[0].save()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call   |
        | Order | Store | make() |
        | Order | ?     | save() |
        | Order | ?     | save() |

    Scenario: A call to Self goes to the same type
      Given the Swift source:
        """swift
        struct Order {
            func place() { Self.log() }
            static func log() {}
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call  |
        | Order | Order | log() |

    Scenario: A type's name calls its initializer
      Given the Swift source:
        """swift
        struct Mailer { func send() {} }
        struct Order {
            func place() { Mailer().send() }
        }
        """
      Then the calls from Order.place are:
        | from  | to     | call   |
        | Order | Mailer | init() |
        | Order | Mailer | send() |

    Scenario: A closure and a function outside any type aren't methods
      Given the Swift source:
        """swift
        func log() {}
        struct Order {
            var onSend: () -> Void
            func place(completion: () -> Void) {
                log()
                print("placed")
                onSend()
                completion()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to | call         |
        | Order | ?  | log()        |
        | Order | ?  | print()      |
        | Order | ?  | onSend()     |
        | Order | ?  | completion() |

    # Order can have it from a type that isn't in the source, such as a superclass.
    Scenario: A bare name that the source doesn't declare is taken for a method of the same type
      Given the Swift source:
        """swift
        class Order: Form {
            func place() { validate() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       |
        | Order | Order | validate() |

    Scenario: A name that starts with a dot belongs to the type that is expected
      Given the Swift source:
        """swift
        enum State { case failed(Int) }
        struct Order {
            var state: State
            mutating func place() { state = .failed(1) }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | State | failed() |

    Scenario: A name that starts with a dot isn't resolved if its type isn't written near it
      Given the Swift source:
        """swift
        enum State { case failed(Int) }
        struct Order {
            func place() { show(.failed(1)) }
            func show(_ state: State) {}
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | ?     | failed() |
        | Order | Order | show()   |

    Scenario: A pattern isn't a call
      Given the Swift source:
        """swift
        enum State { case failed(Int) }
        struct Order {
            var state: State
            func place() {
                if case .failed(let code) = state { show(code) }
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call   |
        | Order | Order | show() |

    # Swift calls limit() to have a value to compare with.
    Scenario: A value to compare with in a pattern can be a call
      Given the Swift source:
        """swift
        enum State { case failed(Int) }
        struct Order {
            var state: State
            func place() {
                if case .failed(limit()) = state { retry() }
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call    |
        | Order | Order | limit() |
        | Order | Order | retry() |

    Scenario: A call on a shared instance goes to its type, and is followed
      Given the Swift source:
        """swift
        struct Store {
            static let shared = Store()
            func save() { Disk.write() }
        }
        struct Order {
            func place() { Store.shared.save() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call    |
        | Order | Store | save()  |
        | Store | Disk  | write() |

    Scenario: A call on another property of a type goes to the property's type
      Given the Swift source:
        """swift
        struct Store {
            static let archive: Archive = open()
        }
        struct Order {
            func place() {
                Store.archive.save()
                Logger.network.info()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to      | call   |
        | Order | Archive | save() |
        | Order | ?       | info() |

    # A type is a participant under the name that each call has for it, so one type can be two.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/337
    @undecided
    Scenario: A nested type is drawn under each name that it is called by
      Given the Swift source:
        """swift
        enum Shop {
            struct Order {
                func place() {
                    pack()
                    Shop.Order.log()
                }
            }
        }
        """
      Then the calls from Shop.Order.place are:
        | from  | to         | call   |
        | Order | Order      | pack() |
        | Order | Shop.Order | log()  |

  Rule: Every call in the method's body is drawn

    Scenario: The calls in a call's arguments come before it, as they run first
      Given the Swift source:
        """swift
        struct Order {
            func place() { charge(total(of: items())) }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | Order | items()  |
        | Order | Order | total()  |
        | Order | Order | charge() |

    Scenario: A chain of calls is drawn from its start
      Given the Swift source:
        """swift
        struct Order {
            func place() { items().sorted().first() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | Order | items()  |
        | Order | ?     | sorted() |
        | Order | ?     | first()  |

    Scenario: The calls in a closure come after the call that it is passed to
      Given the Swift source:
        """swift
        struct Order {
            func place() { retry(times()) { pack() } }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call    |
        | Order | Order | times() |
        | Order | Order | retry() |
        | Order | Order | pack()  |

    Scenario: The calls in a defer come at the end
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                open()
                defer { close() }
                pack()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call    |
        | Order | Order | open()  |
        | Order | Order | pack()  |
        | Order | Order | close() |

    Scenario: Calls in conditions, branches, loops and closures count
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                if isValid() { charge() } else { reject() }
                for item in items() { item.pack() }
                let later = { notify() }
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call      |
        | Order | Order | isValid() |
        | Order | Order | charge()  |
        | Order | Order | reject()  |
        | Order | Order | items()   |
        | Order | ?     | pack()    |
        | Order | Order | notify()  |

    Scenario: Each clause of an #if counts
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                #if DEBUG
                log()
                #else
                charge()
                #endif
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | Order | log()    |
        | Order | Order | charge() |

    Scenario: The condition of an #if isn't a call
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                #if os(macOS)
                log()
                #endif
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call  |
        | Order | Order | log() |

  Rule: A resolved call is followed into the method that it calls

    Scenario: The method can be in another type, an extension or another file
      Given the Swift file "Order.swift":
        """swift
        struct Order {
            func place() { Mailer.send() }
        }
        """
      And the Swift file "Mailer.swift":
        """swift
        enum Mailer {
            static func send() { connect() }
        }
        extension Mailer {
            static func connect() { Socket.open() }
        }
        """
      Then the calls from Order.place are:
        | from   | to     | call      |
        | Order  | Mailer | send()    |
        | Mailer | Mailer | connect() |
        | Mailer | Socket | open()    |

    # The calls in a method come from its type under the name that the call to the method has for it. So Order is two
    # participants here: see "A nested type is drawn under each name that it is called by" above.
    Scenario: A nested type's methods are followed, whichever name they are written with
      Given the Swift source:
        """swift
        enum Shop {
            struct Order {
                func place() {
                    pack()
                    Shop.Order.log()
                }
                static func log() { Console.show() }
            }
        }
        extension Shop.Order {
            func pack() { Box.close() }
        }
        """
      Then the calls from Shop.Order.place are:
        | from       | to         | call    |
        | Order      | Order      | pack()  |
        | Order      | Box        | close() |
        | Order      | Shop.Order | log()   |
        | Shop.Order | Console    | show()  |

    Scenario: Of two types with the same name, a call to self stays in its own
      Given the Swift source:
        """swift
        struct Order {
            func pack() { Bag.close() }
        }
        enum Shop {
            struct Order {
                func place() { pack() }
                func pack() { Box.close() }
            }
        }
        """
      Then the calls from Shop.Order.place are:
        | from  | to    | call    |
        | Order | Order | pack()  |
        | Order | Box   | close() |

    # Swift calls the one in Shop. A type can also be found through a typealias or a superclass, which isn't told apart.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/304
    @undecided
    Scenario: Of two types with the same name, a call to that name is followed into both
      Given the Swift source:
        """swift
        struct Order {
            static func log() { Console.show() }
        }
        enum Shop {
            struct Order {
                static func log() { Till.print() }
            }
            struct Cart {
                func pay() { Order.log() }
            }
        }
        """
      Then the calls from Shop.Cart.pay are:
        | from  | to      | call    |
        | Cart  | Order   | log()   |
        | Order | Console | show()  |
        | Order | Till    | print() |

    Scenario: The calls of a method come right after the call to it
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                validate()
                charge()
            }
            func validate() { check() }
            func charge() { pay() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       |
        | Order | Order | validate() |
        | Order | Order | check()    |
        | Order | Order | charge()   |
        | Order | Order | pay()      |

    Scenario: Calls are followed three deep, or as deep as --depth says
      Given the Swift source:
        """swift
        struct Order {
            func place() { validate() }
            func validate() { check() }
            func check() { look() }
            func look() { log() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       |
        | Order | Order | validate() |
        | Order | Order | check()    |
        | Order | Order | look()     |
      And the calls from Order.place at depth 1 are:
        | from  | to    | call       |
        | Order | Order | validate() |
      And the calls from Order.place at depth 4 are:
        | from  | to    | call       |
        | Order | Order | validate() |
        | Order | Order | check()    |
        | Order | Order | look()     |
        | Order | Order | log()      |

    Scenario: A method is followed once, however often it is called
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                retry()
                retry()
            }
            func retry() { place() }
        }
        """
      Then the calls from Order.place at depth 9 are:
        | from  | to    | call    |
        | Order | Order | retry() |
        | Order | Order | place() |
        | Order | Order | retry() |

    Scenario: A function inside the method is followed too
      Given the Swift source:
        """swift
        struct Order {
            func place() {
                func pack() { wrap() }
                pack()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call   |
        | Order | Order | pack() |
        | Order | Order | wrap() |

    Scenario: The labels of a call tell which overload it calls
      Given the Swift source:
        """swift
        struct Order {
            func place() { charge(card: "1234") }
            func charge(card: String) { pay() }
            func charge(account: String) { transfer() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | Order | charge() |
        | Order | Order | pay()    |

    # Only one of them runs, but types aren't compared.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/304
    @undecided
    Scenario: Overloads with the same labels are all followed
      Given the Swift source:
        """swift
        struct Order {
            func place() { charge(5) }
            func charge(_ amount: Int) { pay() }
            func charge(_ account: String) { transfer() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       |
        | Order | Order | charge()   |
        | Order | Order | pay()      |
        | Order | Order | transfer() |

    Scenario: A trailing closure tells which overload is called too
      Given the Swift source:
        """swift
        struct Order {
            func place() { charge { } }
            func charge(_ done: () -> Void) { pay() }
            func charge(_ amount: Int) { transfer() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     |
        | Order | Order | charge() |
        | Order | Order | pay()    |

    # The arrow goes to the type that calls it, which has no such method of its own.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/337
    @undecided
    Scenario: A method of a superclass or a protocol extension isn't followed
      Given the Swift source:
        """swift
        class Record {
            func save() { Disk.write() }
        }
        protocol Logging {}
        extension Logging {
            func log() { Console.show() }
        }
        final class Order: Record, Logging {
            func place() {
                save()
                log()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call   |
        | Order | Order | save() |
        | Order | Order | log()  |

    # The bodies of initializers and of computed properties are never read.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/337
    @undecided
    Scenario: An initializer isn't followed, and reading a property isn't a call
      Given the Swift source:
        """swift
        struct Mailer {
            init() { connect() }
        }
        struct Order {
            var total: Int { sum() }
            func place() {
                let mailer = Mailer.init()
                let amount = total
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to     | call   |
        | Order | Mailer | init() |

  Rule: A resolved call that is waited for has an asynchronous arrow

    # The diagram has a note for a call that isn't resolved, which doesn't say whether it is asynchronous.
    Scenario: With and without await
      Given the Swift source:
        """swift
        struct Order {
            func place() async throws {
                validate()
                await charge()
                try await Mailer.send()
                await printer.start()
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to     | call       | async |
        | Order | Order  | validate() |       |
        | Order | Order  | charge()   | yes   |
        | Order | Mailer | send()     | yes   |
        | Order | ?      | start()    |       |

    Scenario: Other ways to write an asynchronous call
      Given the Swift source:
        """swift
        struct Order {
            func place() async {
                async let receipt = charge()
                await (validate())
                let count = await items().count
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       | async |
        | Order | Order | charge()   | yes   |
        | Order | Order | validate() | yes   |
        | Order | Order | items()    | yes   |

    # await is for save(), and says only that something in the rest of the expression may be asynchronous too.
    Scenario: A call in an argument is asynchronous if its method is
      Given the Swift source:
        """swift
        struct Order {
            func place() async {
                await save(total(), number())
            }
            func total() async -> Int { 1 }
            func number() -> Int { 2 }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call     | async |
        | Order | Order | total()  | yes   |
        | Order | Order | number() |       |
        | Order | Order | save()   | yes   |

    # The value of the task is waited for. The call that starts the task returns at once.
    Scenario: Waiting for a property of a new instance
      Given the Swift source:
        """swift
        struct Order {
            func place() async {
                await Task.detached { pack() }.value
            }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call       | async |
        | Order | Task  | detached() |       |
        | Order | Order | pack()     |       |

  Rule: A diagram starts from a method that has a body, in a type

    Scenario: What can be an entry point
      Given the Swift source:
        """swift
        func main() { Order().place() }
        protocol Placing { func place() }
        struct Order: Placing {
            init() { reset() }
            var total: Int { sum() }
            func place() {
                func pack() {}
            }
            static func log() {}
        }
        extension Order {
            func cancel() {}
        }
        """
      Then the entry points are:
        | entry point  |
        | Order.cancel |
        | Order.log    |
        | Order.place  |
      And Placing.place is not an entry point
      And Order.init is not an entry point
      And Order.total is not an entry point
      And Order.pack is not an entry point

    Scenario: A method that calls nothing has a diagram with no arrows
      Given the Swift source:
        """swift
        struct Order {
            func place() {}
        }
        """
      Then Order.place makes no calls

    # Of two overloads, only the first is drawn, without a warning.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/337
    @undecided
    Scenario: An overloaded entry point is the first in the source
      Given the Swift source:
        """swift
        struct Order {
            func place(_ count: Int) { pack() }
            func place(_ name: String) { print() }
        }
        """
      Then the calls from Order.place are:
        | from  | to    | call   |
        | Order | Order | pack() |

    # The list has a method in the type's own body under the type's own name, and one in an extension under the name
    # that the extension is written with.
    Scenario: A nested type is given by its whole name, or by its own for a method in its body
      Given the Swift source:
        """swift
        enum Shop {
            struct Order {
                func place() { pack() }
            }
        }
        extension Shop.Order {
            func cancel() { refund() }
        }
        """
      Then the entry points are:
        | entry point       |
        | Order.place       |
        | Shop.Order.cancel |
      And Order.cancel is not an entry point
      And the calls from Shop.Order.place are:
        | from  | to    | call   |
        | Order | Order | pack() |
      And the calls from Order.place are:
        | from  | to    | call   |
        | Order | Order | pack() |

    Scenario: The entry point can be given through a typealias
      Given the Swift source:
        """swift
        struct Order {
            func place() { pack() }
        }
        typealias Purchase = Order
        """
      Then the calls from Purchase.place are:
        | from  | to    | call   |
        | Order | Order | pack() |

  Rule: PlantUML and Mermaid draw the same calls

    Scenario: One diagram in both formats
      Given the Swift source:
        """swift
        struct Order {
            func place() async {
                validate()
                await Mailer.send()
                printer.start()
            }
        }
        """
      Then the PlantUML sequence diagram from Order.place is:
        """
        @startuml
        title Order.place
        participant Order
        participant Mailer

        Order -> Order : validate()
        Order ->> Mailer : send()
        note right of Order: Unresolved: start()
        @enduml
        """
      And the Mermaid sequence diagram from Order.place is:
        """
        sequenceDiagram
        %% title: Order.place
        participant Order
        participant Mailer

        Order->>Order: validate()
        Order-->>Mailer: send()
        Note right of Order: Unresolved: start()
        """
