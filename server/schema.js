module.exports = async db => {
  await db.query(`CREATE TABLE IF NOT EXISTS visits (
  id CHAR(36) PRIMARY KEY, shop VARCHAR(120) NOT NULL,
  outcome VARCHAR(40) NOT NULL, note TEXT NOT NULL, visited_ms BIGINT NOT NULL
) ENGINE=InnoDB CHARACTER SET utf8mb4`);
  await db.query(`CREATE TABLE IF NOT EXISTS visit_photos (
    visit_id CHAR(36) PRIMARY KEY, jpeg MEDIUMBLOB NOT NULL
  ) ENGINE=InnoDB`);
};
