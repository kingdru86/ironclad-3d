CREATE TABLE IF NOT EXISTS ironclad_module_documents (
    module_namespace VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    document_key VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    revision BIGINT NOT NULL DEFAULT 1,
    payload JSON NOT NULL,
    PRIMARY KEY (module_namespace, document_key),
    CONSTRAINT module_document_object CHECK (JSON_TYPE(payload)='OBJECT')
) ENGINE=InnoDB;
