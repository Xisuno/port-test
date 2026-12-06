package com.osudroid.mods

/**
 * Available types of [Mod]s.
 */
enum class ModType(
    /**
     * The string resource key of the localized mod type's name. Localization is resolved by the platform UI layer.
     */
    val stringKey: String
) {
    DifficultyReduction("mod_section_difficulty_reduction"),
    DifficultyIncrease("mod_section_difficulty_increase"),
    Automation("mod_section_difficulty_automation"),
    Conversion("mod_section_difficulty_conversion"),
    Fun("mod_section_fun"),
    System("mod_section_system"),
}