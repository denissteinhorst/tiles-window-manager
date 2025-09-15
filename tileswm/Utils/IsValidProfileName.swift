import Foundation

func isValidProfileName(_ character: Character) -> Bool {
    return character.isLetter ||
           character.isNumber ||
           character == "-" ||
           character == "_" ||
           character == " "
}
