const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'UserScore',
    {
      userId: {
        type: DataTypes.STRING(120),
        primaryKey: true,
        field: 'user_id',
      },
      score: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
      },
      reportCount: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
        field: 'report_count',
      },
      confirmedCount: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
        field: 'confirmed_count',
      },
    },
    {
      tableName: 'user_scores',
      underscored: true,
    }
  );
};
