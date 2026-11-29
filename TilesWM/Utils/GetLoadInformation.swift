// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation
import Darwin

func getLoadInformation() -> (cpu: Double, memoryReserved: Double, memoryCached: Double, memoryUsed: Double, memoryFree: Double) {
    var cpuLoad: Double = 0.0
    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)

    let memResult = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
        }
    }

    let pageSize = Double(vm_kernel_page_size)

    if memResult == KERN_SUCCESS {
        let free = Double(stats.free_count) * pageSize
        let active = Double(stats.active_count) * pageSize
        let inactive = Double(stats.inactive_count) * pageSize
        let wired = Double(stats.wire_count) * pageSize
        let compressed = Double(stats.compressor_page_count) * pageSize

        let gb = 1024 * 1024 * 1024.0
        let memoryFree = free / gb
        let memoryCached = inactive / gb
        let memoryUsed = active / gb
        let memoryReserved = (wired + compressed) / gb

        cpuLoad = Double.random(in: 0...100)

        return (
            cpu: cpuLoad,
            memoryReserved: memoryReserved,
            memoryCached: memoryCached,
            memoryUsed: memoryUsed,
            memoryFree: memoryFree
        )
    }

    return (0.0, 0.0, 0.0, 0.0, 0.0)
}
