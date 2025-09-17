//
//  tileswm_xpcTypes.swift
//  tileswm-xpc
//
//  Created by Denis Steinhorst on 17.09.25.
//

// A sample codable type that contains two numbers to be added together.
struct CalculationRequest: Codable {
    let firstNumber: Int
    let secondNumber: Int
}

// A sample codable type that contains the result of a calculation.
struct CalculationResponse: Codable {
    let result: Int
}
