//
//  TestCoreData.swift
//  StaxTests
//
//  Created by Rovshan Rasulov on 08.11.26.
//

import CoreData
@testable import Stax

enum TestCoreData{
    static let modelName = "Stax"

    /// Uses the app's model instance. Loading a second copy makes Core Data log entity conflicts.
    static func makeContext() -> NSManagedObjectContext {
        let container = NSPersistentContainer(name: modelName, managedObjectModel: PersistenceController.sharedModel)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        container.persistentStoreDescriptions = [description]
        
        container.loadPersistentStores { _, error in
            if let error { fatalError("Test store dont loaded: \(error)") }
        }
        return container.viewContext
    }
}
