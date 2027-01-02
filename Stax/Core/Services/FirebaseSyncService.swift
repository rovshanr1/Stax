//
//  FirebaseSyncService.swift
//  Stax
//
//  Created by Rovshan Rasulov on 09.04.26.
//

import Foundation
import FirebaseFirestore
import FirebaseAuth

protocol FirebaseSyncServiceInterface{
    func syncWorkoutToCloud(workout: WorkoutDomainModel) async throws
    func deleteWorkoutFromCloud(workoutId: String) async throws
    func syncRoutineToCloud(routine: RoutineDomainModel) async throws
    func deleteRoutineFromCloud(routineId: String) async throws
    func fetchInitialDataFromCloud() async throws -> CloudFetchResult
    func deleteDataBaseFromFirebase() async throws
}

enum FirebaseSyncError: LocalizedError {
    case notSignedIn
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "User is not signed in."
        }
    }
}

struct CloudFetchResult {
    let workouts: [WorkoutDomainModel]
    let routines: [RoutineDomainModel]
    let undecodableCount: Int
}

final class FirebaseSyncService: FirebaseSyncServiceInterface {
    
    private let dataBase = Firestore.firestore()
    
    
    //MARK: - Workouts
    func syncWorkoutToCloud(workout: WorkoutDomainModel) async throws {
        try await save(workout, id: workout.id, in: "workouts")
    }
    
    func deleteWorkoutFromCloud(workoutId: String) async throws {
        try await userCollection("workouts").document(workoutId).delete()
    }
    
    //MARK: - Routines
    func syncRoutineToCloud(routine: RoutineDomainModel) async throws {
        try await save(routine, id: routine.id, in: "routines")
    }
    
    func deleteRoutineFromCloud(routineId: String) async throws {
        try await userCollection("routines").document(routineId).delete()
    }
    
    //MARK: - Restore
    func fetchInitialDataFromCloud() async throws -> CloudFetchResult {
        let (workouts, failedWorkouts) = try await fetchAll(WorkoutDomainModel.self, in: "workouts")
        let (routines, failedRoutines) = try await fetchAll(RoutineDomainModel.self, in: "routines")
        
        return CloudFetchResult(workouts: workouts, routines: routines,
                                undecodableCount: failedWorkouts + failedRoutines)
    }
    
    //MARK: - Helpers
    private func userCollection(_ name: String) throws -> CollectionReference {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw FirebaseSyncError.notSignedIn
        }
        
        return dataBase.collection("users").document(uid).collection(name)
    }
    
    private func save<T: Encodable>(_ value: T, id: String, in collection: String) async throws {
        let documentRef = try userCollection(collection).document(id)
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            do {
                try documentRef.setData(from: value, merge: true) { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
    
    private func fetchAll<T: Decodable>(_ type: T.Type, in collection: String) async throws -> (values: [T], failed: Int) {
        let snapshot = try await userCollection(collection).getDocuments()
        
        var values: [T] = []
        var failed = 0
        
        for document in snapshot.documents {
            do{
                values.append(try document.data(as: T.self))
            }catch{
                failed += 1
                print("Undecodable cloud document \(collection)/\(document.documentID): \(error)")
            }
        }
        
        return (values, failed)
    }
    
    //MARK: - Account deletion
    func deleteDataBaseFromFirebase() async throws {
        guard let uid = Auth.auth().currentUser?.uid else{
            let error = NSError(domain: "Auth Error", code: 401, userInfo: [NSLocalizedDescriptionKey: "User do not signin!"])
            throw error
        }
        
        let batch = dataBase.batch()
        
        let userRootRef = dataBase.collection("users").document(uid)
        batch.deleteDocument(userRootRef)
        
        
        for collection in ["workouts", "routines"] {
            let snapshot = try await userRootRef.collection(collection).getDocuments()
            
            for document in snapshot.documents {
                batch.deleteDocument(document.reference)
            }
        }
        
        try await batch.commit()
    }
}

