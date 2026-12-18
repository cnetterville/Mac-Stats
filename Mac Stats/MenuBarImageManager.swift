//
//  MenuBarImageManager.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI
import Combine

class MenuBarImageManager: ObservableObject {
    @Published var menuBarImage: NSImage?
    
    private var systemMonitor: SystemMonitor?
    private var preferences: PreferencesManager?
    private var cancellables = Set<AnyCancellable>()
    
    // Track if we've received actual data (not just initial zero values)
    private var hasReceivedRealData = false
    
    // Add a flag to prevent recursive updates
    private var isUpdating = false
    
    // Add a timer to batch updates
    private var updateTimer: Timer?
    
    // Cache the last image to avoid unnecessary updates
    private var cachedImageData: Data?
    
    // Add a flag to temporarily disable updates during tab transitions
    private var updatesDisabled = false
    
    // Whether the menu bar is currently light; the rendered image uses dark text when true
    private var isLightMenuBar = false

    // In "Rotate" display mode, which stat is showing and the timer that advances it
    private var rotationIndex = 0
    private var rotationTimer: Timer?
    private var rotationTimerInterval: TimeInterval?

    // Default initializer for deferred setup
    init() {}

    func setMenuBarAppearance(isLight: Bool) {
        guard isLight != isLightMenuBar else { return }
        isLightMenuBar = isLight
        cachedImageData = nil
        forceImageUpdate()
    }
    
    // Method to set up dependencies after initialization
    func updateDependencies(systemMonitor: SystemMonitor, preferences: PreferencesManager) {
        self.systemMonitor = systemMonitor
        self.preferences = preferences
        
        // Subscribe to all relevant publishers with async updates. The debounces
        // only coalesce bursts of changes; kept short so the menu bar follows the
        // data within about a tenth of a second.
        systemMonitor.didUpdate
            .debounce(for: .milliseconds(30), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Only schedule updates if not disabled
                guard let self = self, !self.updatesDisabled else { return }
                self.scheduleDelayedUpdate()
            }
            .store(in: &cancellables)
        
        preferences.objectWillChange
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Only schedule updates if not disabled
                guard let self = self else { return }
                self.configureRotationTimer()
                guard !self.updatesDisabled else { return }
                self.scheduleDelayedUpdate()
            }
            .store(in: &cancellables)

        configureRotationTimer()

        // Remote Macs are fetched on their own schedule; redraw when the item shows them.
        PeerStatsService.peersDidChange
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, !self.updatesDisabled, self.preferences?.showMenuBarRemoteMac == true else { return }
                self.scheduleDelayedUpdate()
            }
            .store(in: &cancellables)

        ExternalIPManager.shared.objectWillChange
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Only schedule updates if not disabled
                guard let self = self, !self.updatesDisabled else { return }
                self.scheduleDelayedUpdate()
            }
            .store(in: &cancellables)
    }
    
    /// Runs the rotation timer only while the "Rotate" display mode is on, and
    /// restarts it when the interval changes.
    private func configureRotationTimer() {
        guard let preferences, preferences.menuBarDisplayMode == .rotating else {
            rotationTimer?.invalidate()
            rotationTimer = nil
            rotationTimerInterval = nil
            return
        }
        let interval = preferences.menuBarRotationInterval
        guard rotationTimer == nil || rotationTimerInterval != interval else { return }
        rotationTimer?.invalidate()
        rotationTimerInterval = interval
        rotationTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            // Wraps in MenuBarIconView against the number of visible stats.
            self.rotationIndex &+= 1
            self.forceImageUpdate()
        }
    }

    // Temporarily disable updates (useful during tab transitions)
    func temporarilyDisableUpdates() {
        updatesDisabled = true
        
        // Re-enable after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.updatesDisabled = false
        }
    }
    
    // Explicitly trigger an image update
    func forceImageUpdate() {
        guard !updatesDisabled else { return }
        scheduleDelayedUpdate()
    }
    
    // Schedule a delayed update to ensure we're completely outside any view update cycle
    private func scheduleDelayedUpdate() {
        // Prevent recursive calls or updates when disabled
        guard !isUpdating && !updatesDisabled else { return }
        
        // Cancel any existing timer
        updateTimer?.invalidate()
        
        // A timer hop keeps the render outside any SwiftUI view update; it needs
        // to be a separate run-loop turn, not a long wait.
        updateTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.updateMenuBarImage()
            }
        }
    }
    
    @MainActor
    private func updateMenuBarImage() {
        // Prevent recursive calls or updates when disabled
        guard !isUpdating && !updatesDisabled else { return }
        isUpdating = true
        
        defer { 
            isUpdating = false 
            updateTimer?.invalidate()
            updateTimer = nil
        }
        
        guard let systemMonitor = self.systemMonitor,
              let preferences = self.preferences else { return }
              
        // Check if we have real data (not just initial zero values)
        let hasRealCPUData = systemMonitor.cpuUsage > 0
        let hasRealMemoryData = systemMonitor.memoryUsage.used > 0
        let hasRealDiskData = systemMonitor.diskUsage.free > 0
        let hasRealNetworkData = systemMonitor.networkUsage.upload > 0 || systemMonitor.networkUsage.download > 0
        
        let shouldShowAnyStats = preferences.showMenuBarCPU ||
                                preferences.showMenuBarMemory ||
                                preferences.showMenuBarDisk ||
                                preferences.showMenuBarNetwork ||
                                preferences.showMenuBarBattery
        
        // If we should show stats but haven't received real data yet, wait a bit more
        if shouldShowAnyStats && !hasReceivedRealData {
            // Check if we now have real data
            if hasRealCPUData || hasRealMemoryData || hasRealDiskData || hasRealNetworkData {
                hasReceivedRealData = true
            } else {
                // Still waiting for real data, but let's update anyway after a delay
                // to avoid infinite waiting
                Task {
                    try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
                    await MainActor.run { [weak self] in
                        self?.hasReceivedRealData = true
                        self?.scheduleDelayedUpdate()
                    }
                }
                return
            }
        }
        
        // Create view and generate snapshot in isolated context
        Task.detached { [weak self, systemMonitor, preferences] in
            guard let self = self, !self.updatesDisabled else { return }
            
            await MainActor.run {
                let view = MenuBarIconView(isLightBar: self.isLightMenuBar, rotationIndex: self.rotationIndex)
                    .environment(systemMonitor)
                    .environmentObject(preferences)
                    .environmentObject(ExternalIPManager.shared)
                    .padding(.horizontal, 0)
                    .background(Color.clear)
                
                // Create snapshot in a separate context
                let snapshot = view.snapshot()
                
                // Convert to data for comparison
                if let newImageData = snapshot?.tiffRepresentation {
                    // Only update if the image actually changed and updates aren't disabled
                    if newImageData != self.cachedImageData && !self.updatesDisabled {
                        self.cachedImageData = newImageData
                        
                        // Publish on the next main-queue turn, outside any view update.
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self, !self.updatesDisabled else { return }
                            self.menuBarImage = snapshot
                        }
                    }
                }
            }
        }
    }
    
    deinit {
        updateTimer?.invalidate()
        rotationTimer?.invalidate()
    }
}