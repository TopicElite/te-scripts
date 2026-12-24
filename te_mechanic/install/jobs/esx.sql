-- Job of the default workshop 'mechanic' for ESX (QBCore and Qbox have it already). Skip it if your server has a
-- 'mechanic' job. The grade decides what an employee may do: see 'duty' and 'manage' in Workshops of the settings.
INSERT IGNORE INTO `jobs` (`name`, `label`) VALUES ('mechanic', 'Mechanic');

INSERT IGNORE INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`) VALUES
    ('mechanic', 0, 'recruit', 'Recruit', 12, '{}', '{}'),
    ('mechanic', 1, 'novice', 'Novice', 24, '{}', '{}'),
    ('mechanic', 2, 'experienced', 'Experienced', 36, '{}', '{}'),
    ('mechanic', 3, 'leader', 'Leader', 48, '{}', '{}'),
    ('mechanic', 4, 'boss', 'Boss', 0, '{}', '{}');
