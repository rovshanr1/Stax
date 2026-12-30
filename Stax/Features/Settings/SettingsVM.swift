//
//  SettingsVM.swift
//  Stax
//
//  Created by Rovshan Rasulov on 26.04.26.
//

import Foundation
import Combine

nonisolated enum SettingsItemIdentity: Sendable, Hashable{
    case editProfile
    case editAccount
    case healthKit
    case logout
}

final class SettingsVM {
    
    struct Input {
        let viewDidLoad: PassthroughSubject<Void, Never>
        let itemTapped: PassthroughSubject<SettingsItem, Never>
        let logoutTapped: PassthroughSubject<Void, Never>
        let logoutWithoutUploadConfirmed: PassthroughSubject<Void, Never>
        let toggleHealthKit: PassthroughSubject<Bool, Never>
    }
    
    struct Output {
        let userInfo: CurrentValueSubject<UserModel?, Never>
        let errorMessage: PassthroughSubject<String, Never>
        let isLoading: CurrentValueSubject<Bool, Never>
        let settingData: CurrentValueSubject<[(SettingsSection, [SettingsItem])], Never>
        let preferencesOnTapped: PassthroughSubject<AccountEvent, Never>
        let logoutCompleted: PassthroughSubject<Void, Never>
        let unsyncedWorkoutsFound: PassthroughSubject<Int, Never>
    }
    
    let input: Input
    let output: Output
    
    private var cancellables: Set<AnyCancellable> = []
    
    //Services
    private let authService: AuthServiceProtocol
    private let userManager: UserManager
    private let syncManager: SyncManagerInterface
    private let healthKitManager: HealthKitServiceInterface
    private var preferencesService: AppPreferencesServiceInterface
    private let wipeService: UserDataWipeServiceProtocol
    
    init(userService: UserServiceProtocol = UserService(),
         userManager: UserManager,
         syncManager: SyncManagerInterface,
         healthKitManager: HealthKitServiceInterface = HealthKitService(),
         preferancesService: AppPreferencesServiceInterface = AppPreferencesService(),
         authService: AuthServiceProtocol = AuthService(),
         wipeService: UserDataWipeServiceProtocol = UserDataWipeService()
    ) {
        self.userManager = userManager
        self.syncManager = syncManager
        self.healthKitManager = healthKitManager
        self.preferencesService = preferancesService
        self.authService = authService
        self.wipeService = wipeService
        
        
        self.input = .init(viewDidLoad: .init(),
                           itemTapped: .init(),
                           logoutTapped: . init(),
                           logoutWithoutUploadConfirmed: .init(),
                           toggleHealthKit: .init()
                           
        )
        
        self.output = .init(userInfo: .init(nil),
                            errorMessage: .init(),
                            isLoading: .init(false),
                            settingData: .init([]),
                            preferencesOnTapped: .init(),
                            logoutCompleted: .init(),
                            unsyncedWorkoutsFound: .init()
        )
        
        transform()
    }
    
    private func transform() {
        userManager.currentUserPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] user in
                self?.output.userInfo.send(user)
            }
            .store(in: &cancellables)
        
        input.viewDidLoad
            .sink { [weak self] in
                self?.buildSettingsData()
            }
            .store(in: &cancellables)
        
        input.itemTapped
            .sink { [weak self] item in
                self?.handleItemTap(item)
            }
            .store(in: &cancellables)
        
        input.logoutTapped
            .sink { [weak self] in
                self?.performLogout()
            }
            .store(in: &cancellables)
        
        input.logoutWithoutUploadConfirmed
            .sink { [weak self] in
                self?.performLogout(uploadingFirst: false)
            }
            .store(in: &cancellables)
        
        input.toggleHealthKit
            .sink { [weak self] isEnabled in
                self?.healthKitSyncStatus(isEnabled)
            }
            .store(in: &cancellables)
        
    }
    
    //MARK: - Diffable Data
    private func buildSettingsData() {
        var data: [(SettingsSection, [SettingsItem])] = []
        
        let currentHealthStatus = preferencesService.isHealthKitSyncEnabled
        
        let accountItems: [SettingsItem] = [
            .navigation(id: .editProfile, icon: "person.fill", title: "Profile", color: "#707173"),
            .navigation(id: .editAccount, icon: "lock.fill", title: "Account", color: "#707173")
        ]
        data.append((.account, accountItems))
        
        let preferenceItems: [SettingsItem] = [
            .toggle(id: .healthKit, icon: "heart.fill", title: "Apple Health", isOn: currentHealthStatus, color: "#FF3953")
        ]
        data.append((.preferences, preferenceItems))
        
        
        
        let logoutItem: [SettingsItem] = [
            .logout(id: .logout, title: "Logout")
        ]
        data.append((.logout, logoutItem ))
        
        
        output.settingData.send(data)
    }
    
    //MARK: - Handle events
    private func handleItemTap(_ item: SettingsItem){
        switch item{
        case .navigation(let id, _, _, _):
            switch id{
            case .editProfile:
                output.preferencesOnTapped.send(.editProfile)
            case .editAccount:
                output.preferencesOnTapped.send(.editAccount)
                
            default:
                break
            }
            
        case .toggle:
            break
            
        case .logout(let id, _):
            switch id {
            case .logout:
                performLogout()
                
            default:
                break
            }
        }
    }
    
    
    //MARK: - Helpers
    private func performLogout(uploadingFirst: Bool = true) {
        guard !output.isLoading.value else { return }
        output.isLoading.send(true)
        
        Task{
            do{
                if uploadingFirst {
                    let unsyncedCount = await syncManager.uploadPendingWorkouts()
                    
                    guard unsyncedCount == 0 else {
                        output.isLoading.send(false)
                        output.unsyncedWorkoutsFound.send(unsyncedCount)
                        return
                    }
                }
                
                try await wipeService.wipeAllLocalData()
                try await performAuthSignOut()
                
                // The screen goes away on completion, so loading has to end before it
                output.isLoading.send(false)
                userManager.updateUser(nil)
                output.logoutCompleted.send(())
            }catch{
                output.isLoading.send(false)
                output.errorMessage.send(error.localizedDescription)
            }
        }
    }
    
    private func performAuthSignOut() async throws{
        return try await withCheckedThrowingContinuation { continuation in
            authService.signOut { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    private func healthKitSyncStatus(_ isEnabled: Bool) {
        guard isEnabled else {
            preferencesService.isHealthKitSyncEnabled = false
            return
        }
        
        Task{ [weak self] in
            guard let self else { return }
            
            let granted = await self.healthKitManager.requestAuthorization()
            self.preferencesService.isHealthKitSyncEnabled = granted
            
            if !granted{
                self.output.errorMessage.send("HealthKit access denied")
            }
            
            self.buildSettingsData()
        }
    }
}
