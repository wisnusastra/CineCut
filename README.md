# CineCut iOS — AI Cinema Director & Music-Driven Auto-Editor

Companion iOS studio built for **CineLens iOS** creators:
- **Music Lab (`Music → Shot List`):** On-device Swift `Accelerate/vDSP` beat, BPM, energy, and drop analyzer + optional **Gemini 2.5 Flash Audio** listener that creates a second-by-second shooting blueprint with CineLens LUT recommendations.
- **Second Brain AI Director (`Direct My Cut`):** Analyzes imported video clips (sharpness, motion, luma, golden trim segments, speech) + listens to your music track to auto-assemble a story-ordered cinema cut with beat-snapped edits, speed ramps, transitions, J/L-cut audio ramps, auto-ducking, cinema title cards, and global film polish.
- **100% Native GPU Renderer (`AVMutableComposition` + `CoreImage` Metal):** Zero watermarks, Safe sRGB & Display P3 export directly to Apple Photos (`9:16` Reels, `16:9` YouTube, `2.39:1` Cinema Scope, `4:5` Feed).

*Created by Wisnu Sastra Wijaya*
