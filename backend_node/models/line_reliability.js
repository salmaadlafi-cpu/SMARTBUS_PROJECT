const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'LineReliability',
    {
      line: {
        type: DataTypes.STRING(20),
        primaryKey: true,
      },
      reliabilityScore: {
        type: DataTypes.DECIMAL(5, 2),
        allowNull: false,
        defaultValue: 100,
        field: 'reliability_score',
      },
      confirmedReportsLast24h: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
        field: 'confirmed_reports_last_24h',
      },
    },
    {
      tableName: 'line_reliability',
      underscored: true,
    }
  );
};
