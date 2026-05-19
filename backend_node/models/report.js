const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'Report',
    {
      id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true,
      },
      userId: {
        type: DataTypes.STRING(120),
        allowNull: false,
        field: 'user_id',
      },
      busId: {
        type: DataTypes.INTEGER,
        allowNull: false,
        field: 'bus_id',
      },
      line: {
        type: DataTypes.STRING(20),
        allowNull: false,
      },
      type: {
        type: DataTypes.STRING(40),
        allowNull: false,
      },
      description: {
        type: DataTypes.STRING(240),
        allowNull: false,
        defaultValue: '',
      },
      photoUrl: {
        type: DataTypes.TEXT,
        allowNull: true,
        field: 'photo_url',
      },
      confirmVotes: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
        field: 'confirm_votes',
      },
      denyVotes: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
        field: 'deny_votes',
      },
      voters: {
        type: DataTypes.ARRAY(DataTypes.STRING),
        allowNull: false,
        defaultValue: [],
      },
      status: {
        type: DataTypes.STRING(30),
        allowNull: false,
        defaultValue: 'open',
      },
    },
    {
      tableName: 'reports',
      underscored: true,
      indexes: [{ fields: ['line'] }, { fields: ['status'] }],
    }
  );
};
