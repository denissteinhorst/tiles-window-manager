// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

func isValidProfileName(_ character: Character) -> Bool {
    return character.isLetter ||
           character.isNumber ||
           character == "-" ||
           character == "_" ||
           character == " "
}
