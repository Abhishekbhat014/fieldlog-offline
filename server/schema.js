module.exports = db => db.query(`CREATE TABLE IF NOT EXISTS visits (
  id CHAR(36) PRIMARY KEY, shop VARCHAR(120) NOT NULL,
  outcome VARCHAR(40) NOT NULL, note TEXT NOT NULL, visited_ms BIGINT NOT NULL
) CHARACTER SET utf8mb4`);
