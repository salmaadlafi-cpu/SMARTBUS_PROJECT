const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'Bus',
    {
      id: {
        type: DataTypes.INTEGER,
        autoIncrement: true,
        primaryKey: true,
      },
      number: {
        type: DataTypes.STRING(40),
        allowNull: false,
        unique: true,
      },
      line: {
        type: DataTypes.STRING(20),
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
      speed: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
      },
      status: {
        type: DataTypes.STRING(30),
        allowNull: false,
        defaultValue: 'on_time',
      },
      favorite: {
        type: DataTypes.BOOLEAN,
        allowNull: false,
        defaultValue: false,
      },
    },
    {
      tableName: 'buses',
      underscored: true,
      indexes: [
        { fields: ['line'] },
        { fields: ['location'], using: 'gist' },
      ],
    }
  );
};
