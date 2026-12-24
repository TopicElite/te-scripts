-- Tables of te_apps, created on every start (CREATE TABLE IF NOT EXISTS). The counters of Instapic (posts,
-- followers, likes, comments) and Trendy (videos, followers, likes, saves, views, comments) are kept by triggers, created
-- once when they are missing. Life Invader, the mail owners and the Instapic reports create their own tables
-- in their files. Schema.Wait() blocks until everything exists.
Schema = { ready = false }

local CHARSET = 'DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci'

local TABLES = {
    -- logins of the apps: one row per character, app and account; `active` = the account the apps open with
    [[CREATE TABLE IF NOT EXISTS `te_apps_sessions` (
        `token` CHAR(48) NOT NULL,
        `identifier` VARCHAR(64) NOT NULL,
        `app` VARCHAR(16) NOT NULL,
        `account` VARCHAR(100) NOT NULL,
        `stamp` VARCHAR(64) NOT NULL DEFAULT '',
        `active` TINYINT(1) NOT NULL DEFAULT 0,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`token`),
        KEY `idx_owner` (`identifier`, `app`, `account`)
    ) ]] .. CHARSET,

    -- mail
    [[CREATE TABLE IF NOT EXISTS `te_apps_mail_accounts` (
        `address` VARCHAR(100) NOT NULL,
        `password` VARCHAR(100) NOT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`address`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_mail_messages` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `recipient` VARCHAR(100) NOT NULL,
        `sender` VARCHAR(100) NOT NULL,
        `subject` VARCHAR(100) NOT NULL DEFAULT '',
        `content` TEXT NULL,
        `attachments` TEXT NULL,
        `actions` TEXT NULL,
        `read` TINYINT(1) NOT NULL DEFAULT 0,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_recipient` (`recipient`, `read`),
        KEY `idx_sender` (`sender`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_mail_deleted` (
        `message_id` INT UNSIGNED NOT NULL,
        `address` VARCHAR(100) NOT NULL,
        PRIMARY KEY (`message_id`, `address`)
    ) ]] .. CHARSET,

    -- Instapic
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_accounts` (
        `username` VARCHAR(20) NOT NULL,
        `display_name` VARCHAR(30) NOT NULL,
        `password` VARCHAR(100) NOT NULL,
        `phone_number` VARCHAR(15) NOT NULL,
        `profile_image` VARCHAR(500) NULL,
        `bio` VARCHAR(500) NULL,
        `private` TINYINT(1) NOT NULL DEFAULT 0,
        `verified` TINYINT(1) NOT NULL DEFAULT 0,
        `post_count` INT NOT NULL DEFAULT 0,
        `follower_count` INT NOT NULL DEFAULT 0,
        `following_count` INT NOT NULL DEFAULT 0,
        `date_joined` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`username`),
        KEY `idx_number` (`phone_number`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_posts` (
        `id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `media` TEXT NULL,
        `caption` VARCHAR(500) NOT NULL DEFAULT '',
        `location` VARCHAR(50) NULL,
        `like_count` INT NOT NULL DEFAULT 0,
        `comment_count` INT NOT NULL DEFAULT 0,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_user` (`username`, `timestamp`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_comments` (
        `id` VARCHAR(10) NOT NULL,
        `post_id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `comment` VARCHAR(500) NOT NULL,
        `like_count` INT NOT NULL DEFAULT 0,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_post` (`post_id`)
    ) ]] .. CHARSET,
    -- `id` is the id of a post or (is_comment = 1) of a comment
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_likes` (
        `id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `is_comment` TINYINT(1) NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`, `username`, `is_comment`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_follows` (
        `followed` VARCHAR(20) NOT NULL,
        `follower` VARCHAR(20) NOT NULL,
        PRIMARY KEY (`followed`, `follower`),
        KEY `idx_follower` (`follower`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_follow_requests` (
        `requester` VARCHAR(20) NOT NULL,
        `requestee` VARCHAR(20) NOT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`requester`, `requestee`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_messages` (
        `id` VARCHAR(10) NOT NULL,
        `sender` VARCHAR(20) NOT NULL,
        `recipient` VARCHAR(20) NOT NULL,
        `content` VARCHAR(1000) NULL,
        `attachments` TEXT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_pair` (`sender`, `recipient`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_notifications` (
        `id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `from` VARCHAR(20) NOT NULL,
        `type` VARCHAR(20) NOT NULL,
        `post_id` VARCHAR(10) NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_user` (`username`, `timestamp`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_stories` (
        `id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `image` VARCHAR(500) NOT NULL,
        `metadata` TEXT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_user` (`username`, `timestamp`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_instapic_stories_views` (
        `story_id` VARCHAR(10) NOT NULL,
        `viewer` VARCHAR(20) NOT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`story_id`, `viewer`)
    ) ]] .. CHARSET,

    -- DarkChat
    [[CREATE TABLE IF NOT EXISTS `te_apps_darkchat_accounts` (
        `username` VARCHAR(20) NOT NULL,
        `password` VARCHAR(100) NOT NULL,
        `phone_number` VARCHAR(15) NOT NULL,
        PRIMARY KEY (`username`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_darkchat_channels` (
        `name` VARCHAR(50) NOT NULL,
        `password` VARCHAR(100) NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`name`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_darkchat_members` (
        `channel_name` VARCHAR(50) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        PRIMARY KEY (`channel_name`, `username`),
        KEY `idx_user` (`username`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_darkchat_messages` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `channel` VARCHAR(50) NOT NULL,
        `sender` VARCHAR(20) NOT NULL,
        `content` VARCHAR(1000) NOT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_channel` (`channel`, `id`)
    ) ]] .. CHARSET,

    -- Spark (dating)
    [[CREATE TABLE IF NOT EXISTS `te_apps_spark_accounts` (
        `phone_number` VARCHAR(15) NOT NULL,
        `name` VARCHAR(50) NOT NULL,
        `photos` TEXT NULL,
        `bio` VARCHAR(500) NULL,
        `dob` DATE NOT NULL,
        `is_male` TINYINT(1) NOT NULL,
        `interested_men` TINYINT(1) NOT NULL,
        `interested_women` TINYINT(1) NOT NULL,
        `active` TINYINT(1) NOT NULL DEFAULT 1,
        `last_seen` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`phone_number`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_spark_swipes` (
        `swiper` VARCHAR(15) NOT NULL,
        `swipee` VARCHAR(15) NOT NULL,
        `liked` TINYINT(1) NOT NULL DEFAULT 0,
        PRIMARY KEY (`swiper`, `swipee`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_spark_matches` (
        `phone_number_1` VARCHAR(15) NOT NULL,
        `phone_number_2` VARCHAR(15) NOT NULL,
        `latest_message` VARCHAR(1000) NULL,
        `latest_message_timestamp` TIMESTAMP NULL,
        `latest_sender` VARCHAR(15) NULL,
        `phone_number_1_has_unread` TINYINT(1) NOT NULL DEFAULT 0,
        `phone_number_2_has_unread` TINYINT(1) NOT NULL DEFAULT 0,
        PRIMARY KEY (`phone_number_1`, `phone_number_2`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_spark_messages` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `sender` VARCHAR(15) NOT NULL,
        `recipient` VARCHAR(15) NOT NULL,
        `content` VARCHAR(1000) NULL,
        `attachments` TEXT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_pair` (`sender`, `recipient`)
    ) ]] .. CHARSET,

    -- notes and ads (YellowPages = pages, Marketplace = market)
    [[CREATE TABLE IF NOT EXISTS `te_apps_notes` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `phone_number` VARCHAR(15) NOT NULL,
        `title` VARCHAR(100) NOT NULL DEFAULT '',
        `content` TEXT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`phone_number`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_pages_posts` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `phone_number` VARCHAR(15) NOT NULL,
        `title` VARCHAR(50) NOT NULL,
        `description` VARCHAR(1000) NOT NULL,
        `attachment` VARCHAR(500) NULL,
        `price` INT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`phone_number`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_market_posts` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `phone_number` VARCHAR(15) NOT NULL,
        `title` VARCHAR(50) NOT NULL,
        `description` VARCHAR(1000) NOT NULL,
        `attachments` TEXT NULL,
        `price` INT NOT NULL DEFAULT 0,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`phone_number`)
    ) ]] .. CHARSET,

    -- Trendy (short videos); counters are kept by triggers
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_accounts` (
        `username` VARCHAR(20) NOT NULL,
        `name` VARCHAR(30) NOT NULL,
        `password` VARCHAR(100) NOT NULL,
        `phone_number` VARCHAR(15) NOT NULL,
        `avatar` VARCHAR(500) NULL,
        `bio` VARCHAR(100) NULL,
        `verified` TINYINT(1) NOT NULL DEFAULT 0,
        `follower_count` INT NOT NULL DEFAULT 0,
        `following_count` INT NOT NULL DEFAULT 0,
        `video_count` INT NOT NULL DEFAULT 0,
        `date_joined` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`username`),
        KEY `idx_number` (`phone_number`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_follows` (
        `followed` VARCHAR(20) NOT NULL,
        `follower` VARCHAR(20) NOT NULL,
        PRIMARY KEY (`followed`, `follower`),
        KEY `idx_follower` (`follower`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_videos` (
        `id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `src` VARCHAR(500) NOT NULL,
        `caption` VARCHAR(100) NOT NULL DEFAULT '',
        `likes` INT NOT NULL DEFAULT 0,
        `comments` INT NOT NULL DEFAULT 0,
        `views` INT NOT NULL DEFAULT 0,
        `saves` INT NOT NULL DEFAULT 0,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_user` (`username`, `timestamp`),
        KEY `idx_time` (`timestamp`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_likes` (
        `username` VARCHAR(20) NOT NULL,
        `video_id` VARCHAR(10) NOT NULL,
        PRIMARY KEY (`username`, `video_id`),
        KEY `idx_video` (`video_id`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_saves` (
        `username` VARCHAR(20) NOT NULL,
        `video_id` VARCHAR(10) NOT NULL,
        PRIMARY KEY (`username`, `video_id`),
        KEY `idx_video` (`video_id`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_views` (
        `username` VARCHAR(20) NOT NULL,
        `video_id` VARCHAR(10) NOT NULL,
        PRIMARY KEY (`username`, `video_id`),
        KEY `idx_video` (`video_id`)
    ) ]] .. CHARSET,
    [[CREATE TABLE IF NOT EXISTS `te_apps_trendy_comments` (
        `id` VARCHAR(10) NOT NULL,
        `video_id` VARCHAR(10) NOT NULL,
        `username` VARCHAR(20) NOT NULL,
        `reply_to` VARCHAR(10) NULL,
        `comment` VARCHAR(550) NOT NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_video` (`video_id`, `timestamp`),
        KEY `idx_reply` (`reply_to`)
    ) ]] .. CHARSET,
}

-- name → body; created only when information_schema does not list them (MySQL has no CREATE TRIGGER IF NOT EXISTS)
local TRIGGERS = {
    te_apps_instapic_post_add = [[AFTER INSERT ON `te_apps_instapic_posts` FOR EACH ROW
        UPDATE `te_apps_instapic_accounts` SET `post_count` = `post_count` + 1 WHERE `username` = NEW.`username`]],
    te_apps_instapic_post_remove = [[AFTER DELETE ON `te_apps_instapic_posts` FOR EACH ROW
        UPDATE `te_apps_instapic_accounts` SET `post_count` = GREATEST(`post_count` - 1, 0) WHERE `username` = OLD.`username`]],
    te_apps_instapic_follow_add = [[AFTER INSERT ON `te_apps_instapic_follows` FOR EACH ROW BEGIN
        UPDATE `te_apps_instapic_accounts` SET `follower_count` = `follower_count` + 1 WHERE `username` = NEW.`followed`;
        UPDATE `te_apps_instapic_accounts` SET `following_count` = `following_count` + 1 WHERE `username` = NEW.`follower`;
    END]],
    te_apps_instapic_follow_remove = [[AFTER DELETE ON `te_apps_instapic_follows` FOR EACH ROW BEGIN
        UPDATE `te_apps_instapic_accounts` SET `follower_count` = GREATEST(`follower_count` - 1, 0) WHERE `username` = OLD.`followed`;
        UPDATE `te_apps_instapic_accounts` SET `following_count` = GREATEST(`following_count` - 1, 0) WHERE `username` = OLD.`follower`;
    END]],
    -- a like of a comment writes into the comments: never delete likes with a statement that reads the comments
    te_apps_instapic_like_add = [[AFTER INSERT ON `te_apps_instapic_likes` FOR EACH ROW BEGIN
        IF NEW.`is_comment` = 1 THEN
            UPDATE `te_apps_instapic_comments` SET `like_count` = `like_count` + 1 WHERE `id` = NEW.`id`;
        ELSE
            UPDATE `te_apps_instapic_posts` SET `like_count` = `like_count` + 1 WHERE `id` = NEW.`id`;
        END IF;
    END]],
    te_apps_instapic_like_remove = [[AFTER DELETE ON `te_apps_instapic_likes` FOR EACH ROW BEGIN
        IF OLD.`is_comment` = 1 THEN
            UPDATE `te_apps_instapic_comments` SET `like_count` = GREATEST(`like_count` - 1, 0) WHERE `id` = OLD.`id`;
        ELSE
            UPDATE `te_apps_instapic_posts` SET `like_count` = GREATEST(`like_count` - 1, 0) WHERE `id` = OLD.`id`;
        END IF;
    END]],
    te_apps_instapic_comment_add = [[AFTER INSERT ON `te_apps_instapic_comments` FOR EACH ROW
        UPDATE `te_apps_instapic_posts` SET `comment_count` = `comment_count` + 1 WHERE `id` = NEW.`post_id`]],
    te_apps_instapic_comment_remove = [[AFTER DELETE ON `te_apps_instapic_comments` FOR EACH ROW
        UPDATE `te_apps_instapic_posts` SET `comment_count` = GREATEST(`comment_count` - 1, 0) WHERE `id` = OLD.`post_id`]],

    te_apps_trendy_follow_add = [[AFTER INSERT ON `te_apps_trendy_follows` FOR EACH ROW BEGIN
        UPDATE `te_apps_trendy_accounts` SET `follower_count` = `follower_count` + 1 WHERE `username` = NEW.`followed`;
        UPDATE `te_apps_trendy_accounts` SET `following_count` = `following_count` + 1 WHERE `username` = NEW.`follower`;
    END]],
    te_apps_trendy_follow_remove = [[AFTER DELETE ON `te_apps_trendy_follows` FOR EACH ROW BEGIN
        UPDATE `te_apps_trendy_accounts` SET `follower_count` = GREATEST(`follower_count` - 1, 0) WHERE `username` = OLD.`followed`;
        UPDATE `te_apps_trendy_accounts` SET `following_count` = GREATEST(`following_count` - 1, 0) WHERE `username` = OLD.`follower`;
    END]],
    te_apps_trendy_video_add = [[AFTER INSERT ON `te_apps_trendy_videos` FOR EACH ROW
        UPDATE `te_apps_trendy_accounts` SET `video_count` = `video_count` + 1 WHERE `username` = NEW.`username`]],
    te_apps_trendy_video_remove = [[AFTER DELETE ON `te_apps_trendy_videos` FOR EACH ROW
        UPDATE `te_apps_trendy_accounts` SET `video_count` = GREATEST(`video_count` - 1, 0) WHERE `username` = OLD.`username`]],
    te_apps_trendy_like_add = [[AFTER INSERT ON `te_apps_trendy_likes` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `likes` = `likes` + 1 WHERE `id` = NEW.`video_id`]],
    te_apps_trendy_like_remove = [[AFTER DELETE ON `te_apps_trendy_likes` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `likes` = GREATEST(`likes` - 1, 0) WHERE `id` = OLD.`video_id`]],
    te_apps_trendy_save_add = [[AFTER INSERT ON `te_apps_trendy_saves` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `saves` = `saves` + 1 WHERE `id` = NEW.`video_id`]],
    te_apps_trendy_save_remove = [[AFTER DELETE ON `te_apps_trendy_saves` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `saves` = GREATEST(`saves` - 1, 0) WHERE `id` = OLD.`video_id`]],
    te_apps_trendy_view_add = [[AFTER INSERT ON `te_apps_trendy_views` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `views` = `views` + 1 WHERE `id` = NEW.`video_id`]],
    te_apps_trendy_view_remove = [[AFTER DELETE ON `te_apps_trendy_views` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `views` = GREATEST(`views` - 1, 0) WHERE `id` = OLD.`video_id`]],
    te_apps_trendy_comment_add = [[AFTER INSERT ON `te_apps_trendy_comments` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `comments` = `comments` + 1 WHERE `id` = NEW.`video_id`]],
    te_apps_trendy_comment_remove = [[AFTER DELETE ON `te_apps_trendy_comments` FOR EACH ROW
        UPDATE `te_apps_trendy_videos` SET `comments` = GREATEST(`comments` - 1, 0) WHERE `id` = OLD.`video_id`]],
}

MySQL.ready(function()
    -- A failed CREATE is printed with its table; te_apps then stays inactive (Schema.Wait does not return).
    if not TESchema.new():runStatements(TABLES) then return end
    local have = {}
    for _, row in ipairs(MySQL.query.await(
        "SELECT `TRIGGER_NAME` AS `name` FROM information_schema.TRIGGERS WHERE `TRIGGER_SCHEMA` = DATABASE() AND `TRIGGER_NAME` LIKE 'te\\_apps\\_%'") or {}) do
        have[row.name] = true
    end
    for name, body in pairs(TRIGGERS) do
        if not have[name] then
            local ok, err = pcall(MySQL.query.await, ('CREATE TRIGGER `%s` %s'):format(name, body))
            if not ok then print(('^1[te_apps] trigger %s could not be created: %s^0'):format(name, tostring(err))) end
        end
    end
    Schema.ready = true
end)

function Schema.Wait()
    while not Schema.ready do Wait(50) end
end
