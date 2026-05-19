const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'EtaInfo',
    {
      id: {
        type: DataTypes.INTEGER,
        autoIncrement: true,
        primaryKey: true,
      },
      busId: {
        type: DataTypes.INTEGER,
        allowNull: false,
        field: 'bus_id',
      },
      stopId: {
        type: DataTypes.INTEGER,
        allowNull: false,
        field: 'stop_id',
      },
      etaMinutes: {
        type: DataTypes.INTEGER,
        allowNull: false,
        field: 'eta_minutes',
      },
      delayed: {
        type: DataTypes.BOOLEAN,
        allowNull: false,
        defaultValue: false,
      },
      source: {
        type: DataTypes.STRING(40),
        allowNull: false,
        defaultValue: 'classic',
      },
    },
    {
      tableName: 'eta_infos',
      underscored: true,
      indexes: [{ fields: ['bus_id', 'stop_id'] }],
    }
  );
};
