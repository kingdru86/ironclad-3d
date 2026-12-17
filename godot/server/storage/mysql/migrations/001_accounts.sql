-- Applied by MySQL's initialization mechanism, not by ordinary game clients.
CREATE TABLE IF NOT EXISTS ironclad_auth_state (
    id TINYINT PRIMARY KEY,
    revision BIGINT NOT NULL DEFAULT 0,
    schema_version INT NOT NULL DEFAULT 1
) ENGINE=InnoDB;
INSERT IGNORE INTO ironclad_auth_state (id) VALUES (1);

CREATE TABLE IF NOT EXISTS ironclad_auth_accounts (
    username VARCHAR(24) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    user_id CHAR(8) CHARACTER SET ascii COLLATE ascii_bin NOT NULL UNIQUE,
    payload JSON NOT NULL,
    CONSTRAINT auth_payload_object CHECK (JSON_TYPE(payload)='OBJECT')
) ENGINE=InnoDB;

DELIMITER //
CREATE PROCEDURE ironclad_auth_save(IN expected_revision BIGINT, IN document JSON)
SQL SECURITY INVOKER
BEGIN
    DECLARE current_revision BIGINT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    START TRANSACTION;
    SELECT revision INTO current_revision FROM ironclad_auth_state WHERE id=1 FOR UPDATE;
    IF current_revision <> expected_revision THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Authentication revision conflict';
    END IF;
    IF JSON_TYPE(document) <> 'OBJECT' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Account document must be an object';
    END IF;
    DELETE FROM ironclad_auth_accounts;
    INSERT INTO ironclad_auth_accounts (username,user_id,payload)
    SELECT entry.username,
           JSON_UNQUOTE(JSON_EXTRACT(document,CONCAT('$.',JSON_QUOTE(entry.username),'.user_id'))),
           JSON_EXTRACT(document,CONCAT('$.',JSON_QUOTE(entry.username)))
    FROM JSON_TABLE(JSON_KEYS(document),'$[*]' COLUMNS(username VARCHAR(24) PATH '$')) AS entry;
    UPDATE ironclad_auth_state SET revision=revision+1 WHERE id=1;
    COMMIT;
    SELECT current_revision+1;
END//
DELIMITER ;
