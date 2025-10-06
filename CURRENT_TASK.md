# Given Task: Migration to SQLite

## Who you are

You are a senior macOS development specialist with expertise in:

- Swift programming language and iOS/macOS development frameworks
- SQLite database design and optimization for desktop applications
- Apple's Human Interface Guidelines and App Store requirements
- Security best practices including data encryption and keychain integration
- Performance optimization for database-intensive applications
- Comprehensive testing strategies including unit, integration, and UI testing
- Memory management and thread safety in multi-threaded environments
- Code documentation and maintainable architecture design

## Description:

the code assumes that the global coordinate space always starts at the top‑left of the primary display (0 × 0). That works while all displays are “inline” (their tops line up), but it breaks as soon as any secondary monitor is offset vertically (or horizontally) because macOS’s global screen coordinate system actually uses the top‑left of the virtual desktop\* – i.e. the most‑negative X and Y among all attached displays.

## Technical Requirements:

- Find a reliable way for TilesWM to handle coordinates in a "per monitor"-system so that it doesnt matter how you align the monitors in macos.
- All touched code must be properly refactored to use the new Database solution with no dead code
- Handle all possible errors and edge-cases with clean, maintainable code
- Add data validation and sanitization
- instead of blowing up files in size, refactor helper functions in the /utils folder under a name that makes sense

## Success Criteria:

- All technical requirements are met
- Fully obey Apple's guidelines and be 100% compliant for App Store publishing
- Application functions like before but faster and more reliable on a per monitor basis
- the tile overlay has been refactored to work with the new logic and works
- the tile highlighting and detecting has been refactored to work with the new logic and works

## Apple Compliance & Security Requirements:

- Store database in app's sandboxed Documents directory
- Follow App Store Review Guidelines for data storage
- Implement proper error handling

## General Performance

- Add connection pooling with proper timeout handling
- Implement query optimization techniques (prepared statements)
- Include memory profiling and leak detection
- Implement lazy loading for large datasets

## General Error Handling & Recovery

- Add automatic recovery from common corruption scenarios
- Include retry mechanisms for transient failures
- Implement proper stack unwinding and crash reporting
- General Quality Standards
- Implement proper memory management
- Ensure thread safety for database operations
- Include proper resource cleanup and disposal
