//
//  TuringMapLabels.swift
//  TuringSim
//
//  Created by Steve Roe on 1/4/26.
//

import Foundation

@Observable
class TuringMapLabels {
    /// Built from ``SimPreset/all`` so the preset table lives in one place.
    var labels: [TuringMapPoint: String] = Dictionary(
        uniqueKeysWithValues: SimPreset.all.map { ($0.point, $0.name) }
    )
    
    func getLabel(forPoint point: TuringMapPoint) -> String? {
        return labels[point]
    }
}
