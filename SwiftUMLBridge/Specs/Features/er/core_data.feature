# Living documentation of the ER diagram `swiftumlbridge er` draws of a Core Data model, run as tests by
# SwiftUMLBridgeSpecs: see Specs/README.md.

Feature: An ER diagram draws the entities of a Core Data model
  swiftumlbridge er School.xcdatamodeld reads the model that Xcode's editor writes, and draws a box for each entity and a
  line for each relationship.

  Rule: An entity has its attributes, and a relationship says how many at each end

    Scenario: A course with many notes
      Given the Core Data model "School.xcdatamodeld":
        """xml
        <model>
            <entity name="Course">
                <attribute name="title" attributeType="String"/>
                <attribute name="room" optional="YES" attributeType="String"/>
                <relationship name="notes" optional="YES" toMany="YES" destinationEntity="Note" inverseName="course" inverseEntity="Note"/>
            </entity>
            <entity name="Note">
                <attribute name="text" attributeType="String"/>
                <relationship name="course" maxCount="1" destinationEntity="Course" inverseName="notes" inverseEntity="Course"/>
            </entity>
        </model>
        """
      Then the entities are:
        | entity | attribute | type    |
        | Course | title     | String  |
        | Course | room      | String? |
        | Note   | text      | String  |
      And the ER diagram's relationships are:
        """
        Course ||--o{ Note : notes
        """

    # Today the line says that a student is in exactly one course. The model says what both ends are, and only one is read.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/381
    @wip
    Scenario: A many-to-many is many at both ends
      Given the Core Data model "School.xcdatamodeld":
        """xml
        <model>
            <entity name="Course">
                <relationship name="students" optional="YES" toMany="YES" destinationEntity="Student" inverseName="courses" inverseEntity="Student"/>
            </entity>
            <entity name="Student">
                <relationship name="courses" optional="YES" toMany="YES" destinationEntity="Course" inverseName="students" inverseEntity="Course"/>
            </entity>
        </model>
        """
      Then the ER diagram's relationships are:
        """
        Course }o--o{ Student : students
        """

    # Today the line says that many people share a card.
    # https://github.com/Joseph-Cursio/SwiftUMLStudio/issues/381
    @wip
    Scenario: A one-to-one is one at both ends
      Given the Core Data model "School.xcdatamodeld":
        """xml
        <model>
            <entity name="Person">
                <relationship name="card" optional="YES" maxCount="1" destinationEntity="Card" inverseName="owner" inverseEntity="Card"/>
            </entity>
            <entity name="Card">
                <relationship name="owner" optional="YES" maxCount="1" destinationEntity="Person" inverseName="card" inverseEntity="Person"/>
            </entity>
        </model>
        """
      Then the ER diagram's relationships are:
        """
        Person |o--o| Card : card
        """

  Rule: An entity with a parent has a line to it

    Scenario: A teacher is a person
      Given the Core Data model "School.xcdatamodeld":
        """xml
        <model>
            <entity name="Person">
                <attribute name="name" attributeType="String"/>
            </entity>
            <entity name="Teacher" parentEntity="Person">
                <attribute name="subject" attributeType="String"/>
            </entity>
        </model>
        """
      Then the ER diagram's relationships are:
        """
        Teacher }o--|| Person : is a
        """
