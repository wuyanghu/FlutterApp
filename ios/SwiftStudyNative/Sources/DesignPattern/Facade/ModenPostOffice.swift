//
//  ModenPostOffice.swift
//  DesignPattern
//
//  Created by wupeng on 2020/12/27.
//

import Foundation

class ModenPostOffice {
    var letterProcess:ILetterProcess
    var letterPolice:Police
    
    init() {
        letterProcess = LetterProcessImpl.init()
        letterPolice = Police.init()
    }
    
    func sendLetter(_ context:String,_ address:String) {
        letterProcess.writeContext(context)
        letterProcess.fillEnvelope(address)
        letterPolice.checkLetter(letterProcess)
        letterProcess.letterInotoEnvelope()
        letterProcess.sendLetter()
    }

}
