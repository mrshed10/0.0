import '../../core/cv/cv_model.dart';
import '../../l10n/gen/app_localizations.dart';

String templateLabel(AppLocalizations l, CvTemplate t) => switch (t) {
  CvTemplate.chronological => l.cvTplChronological,
  CvTemplate.functional => l.cvTplFunctional,
  CvTemplate.hybrid => l.cvTplHybrid,
  CvTemplate.academic => l.cvTplAcademic,
};

String templateDesc(AppLocalizations l, CvTemplate t) => switch (t) {
  CvTemplate.chronological => l.cvTplChronologicalDesc,
  CvTemplate.functional => l.cvTplFunctionalDesc,
  CvTemplate.hybrid => l.cvTplHybridDesc,
  CvTemplate.academic => l.cvTplAcademicDesc,
};

String sectorLabel(AppLocalizations l, CvSector s) => switch (s) {
  CvSector.tech => l.cvSectorTech,
  CvSector.engineering => l.cvSectorEngineering,
  CvSector.management => l.cvSectorManagement,
  CvSector.finance => l.cvSectorFinance,
  CvSector.health => l.cvSectorHealth,
  CvSector.education => l.cvSectorEducation,
  CvSector.sales => l.cvSectorSales,
  CvSector.freelance => l.cvSectorFreelance,
};

String sectionLabel(AppLocalizations l, CvSection s) => switch (s) {
  CvSection.objective => l.cvSecObjective,
  CvSection.personalDetails => l.cvSecPersonal,
  CvSection.experience => l.cvSecExperience,
  CvSection.education => l.cvSecEducation,
  CvSection.projects => l.cvSecProjects,
  CvSection.skills => l.cvSecSkills,
  CvSection.certificates => l.cvSecCertificates,
  CvSection.languages => l.cvSecLanguages,
  CvSection.achievements => l.cvSecAchievements,
  CvSection.hobbies => l.cvSecHobbies,
};
