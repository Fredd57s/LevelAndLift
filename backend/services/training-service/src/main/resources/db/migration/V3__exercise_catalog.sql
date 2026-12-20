CREATE TABLE exercise_catalog (
    id varchar(36) PRIMARY KEY,
    owner_id varchar(255),
    name varchar(120) NOT NULL,
    search_name varchar(120) NOT NULL,
    muscle_group varchar(24) NOT NULL,
    equipment varchar(24) NOT NULL,
    exercise_type varchar(24) NOT NULL,
    UNIQUE (owner_id, search_name)
);

ALTER TABLE quest_exercises
    ADD COLUMN catalog_id varchar(36) REFERENCES exercise_catalog(id);

INSERT INTO exercise_catalog (id, name, search_name, muscle_group, equipment, exercise_type) VALUES
    ('d3439c8f-6f4b-4640-8b1d-240779690001', 'Sentadilla con barra', 'sentadilla con barra', 'LEGS', 'BARBELL', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690002', 'Sentadilla libre', 'sentadilla libre', 'LEGS', 'BODYWEIGHT', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690003', 'Peso muerto', 'peso muerto', 'BACK', 'BARBELL', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690004', 'Press de banca', 'press de banca', 'CHEST', 'BARBELL', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690005', 'Press con mancuernas', 'press con mancuernas', 'CHEST', 'DUMBBELLS', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690006', 'Flexiones', 'flexiones', 'CHEST', 'BODYWEIGHT', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690007', 'Remo con mancuerna', 'remo con mancuerna', 'BACK', 'DUMBBELLS', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690008', 'Dominadas', 'dominadas', 'BACK', 'PULL_UP_BAR', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690009', 'Press militar', 'press militar', 'SHOULDERS', 'DUMBBELLS', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690010', 'Elevación lateral', 'elevacion lateral', 'SHOULDERS', 'DUMBBELLS', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690011', 'Curl de bíceps', 'curl de biceps', 'ARMS', 'DUMBBELLS', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690012', 'Extensión de tríceps con banda', 'extension de triceps con banda', 'ARMS', 'RESISTANCE_BANDS', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690013', 'Plancha abdominal', 'plancha abdominal', 'CORE', 'BODYWEIGHT', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690014', 'Puente de glúteos', 'puente de gluteos', 'GLUTES', 'BODYWEIGHT', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690015', 'Zancadas', 'zancadas', 'LEGS', 'BODYWEIGHT', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690016', 'Prensa de piernas', 'prensa de piernas', 'LEGS', 'MACHINE', 'STRENGTH'),
    ('d3439c8f-6f4b-4640-8b1d-240779690017', 'Saltos de tijera', 'saltos de tijera', 'FULL_BODY', 'BODYWEIGHT', 'CARDIO'),
    ('d3439c8f-6f4b-4640-8b1d-240779690018', 'Bicicleta estática', 'bicicleta estatica', 'LEGS', 'MACHINE', 'CARDIO'),
    ('d3439c8f-6f4b-4640-8b1d-240779690019', 'Rotación torácica', 'rotacion toracica', 'BACK', 'BODYWEIGHT', 'MOBILITY'),
    ('d3439c8f-6f4b-4640-8b1d-240779690020', 'Balanceo con pesa rusa', 'balanceo con pesa rusa', 'FULL_BODY', 'KETTLEBELL', 'STRENGTH');
