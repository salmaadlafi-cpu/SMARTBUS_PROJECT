const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'BusStop',
    {
      id: {
        type: DataTypes.INTEGER,
        autoIncrement: true,
        primaryKey: true,
      },
      name: {
        type: DataTypes.STRING(120),
        allowNull: false,
      },
      latitude: {
        type: DataTypes.DECIMAL(10, 7),
        allowNull: false,
      },
      longitude: {
        type: DataTypes.DECIMAL(10, 7),
        allowNull: false,
      },
      location: {
        type: DataTypes.GEOGRAPHY('POINT', 4326),
        allowNull: false,
      },
      line: {
        type: DataTypes.STRING(20),
        allowNull: false,
      },
    },
    {
      tableName: 'bus_stops',
      underscored: true,
      indexes: [
        { fields: ['line'] },
        { unique: true, fields: ['line', 'name'] },
        { fields: ['location'], using: 'gist' },
      ],
    }
  );
};
