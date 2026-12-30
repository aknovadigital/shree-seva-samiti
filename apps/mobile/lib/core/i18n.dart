String currentLang = 'en';
String t(String s) => s;
String tr(Map m, String k) => '${(currentLang == 'en' ? null : m['${k}_$currentLang']) ?? m[k] ?? ''}';
