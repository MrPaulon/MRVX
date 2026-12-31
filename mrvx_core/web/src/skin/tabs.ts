// What the appearance editor shows. The keys are those of lib/appearance.lua; tests/skin.lua compares the two.
import { Drama, Droplets, Glasses, Scissors, Shirt, Smile, Users, type LucideIcon } from 'lucide-react'

export type View = 'head' | 'torso' | 'body' | 'legs' | 'feet'
export type Field = {
  key: string
  label: string
  view?: View // when it differs from the tab's
  sex?: 'm'
  parents?: 'mother' | 'father'
  ends?: [string, string] // plain slider between two extremes
  opacity?: boolean
  texture?: boolean
  colors?: { key: string; label: string; palette: 'hair' | 'makeup' }[]
}
export type Tab = { label: string; icon: LucideIcon; view: View; fields: Field[] }

const color = (key: string, palette: 'hair' | 'makeup', label = 'Couleur') => ({ key, label, palette })

export const tabs: Tab[] = [
  { label: 'Origines', icon: Users, view: 'head', fields: [
    { key: 'mother', label: 'Mère', parents: 'mother' },
    { key: 'father', label: 'Père', parents: 'father' },
    { key: 'shapeMix', label: 'Forme du visage', ends: ['Mère', 'Père'] },
    { key: 'skinMix', label: 'Couleur de peau', ends: ['Mère', 'Père'] },
  ] },
  { label: 'Visage', icon: Smile, view: 'head', fields: [
    { key: 'eyes', label: 'Couleur des yeux' },
    { key: 'feature11', label: 'Ouverture des yeux', ends: ['Ouverts', 'Plissés'] },
    { key: 'feature6', label: 'Hauteur des sourcils', ends: ['Hauts', 'Bas'] },
    { key: 'feature7', label: 'Avancée des sourcils', ends: ['Rentrés', 'Avancés'] },
    { key: 'feature0', label: 'Largeur du nez', ends: ['Fin', 'Large'] },
    { key: 'feature1', label: 'Hauteur du nez', ends: ['Haut', 'Bas'] },
    { key: 'feature2', label: 'Longueur du nez', ends: ['Long', 'Court'] },
    { key: 'feature3', label: 'Arête du nez', ends: ['Creusée', 'Bombée'] },
    { key: 'feature4', label: 'Pointe du nez', ends: ['Haute', 'Basse'] },
    { key: 'feature5', label: 'Déviation du nez', ends: ['Gauche', 'Droite'] },
    { key: 'feature8', label: 'Hauteur des pommettes', ends: ['Hautes', 'Basses'] },
    { key: 'feature9', label: 'Largeur des pommettes', ends: ['Étroites', 'Larges'] },
    { key: 'feature10', label: 'Joues', ends: ['Pleines', 'Creuses'] },
    { key: 'feature12', label: 'Lèvres', ends: ['Épaisses', 'Fines'] },
    { key: 'feature13', label: 'Largeur de la mâchoire', ends: ['Étroite', 'Large'] },
    { key: 'feature14', label: 'Forme de la mâchoire', ends: ['Ronde', 'Carrée'] },
    { key: 'feature15', label: 'Hauteur du menton', ends: ['Haut', 'Bas'] },
    { key: 'feature16', label: 'Avancée du menton', ends: ['Rentré', 'Avancé'] },
    { key: 'feature17', label: 'Forme du menton', ends: ['Pointu', 'Carré'] },
    { key: 'feature18', label: 'Fossette du menton', ends: ['Légère', 'Marquée'] },
    { key: 'feature19', label: 'Cou', ends: ['Fin', 'Épais'] },
  ] },
  { label: 'Peau', icon: Droplets, view: 'head', fields: [
    { key: 'overlay0', label: 'Imperfections', opacity: true },
    { key: 'overlay3', label: 'Rides', opacity: true },
    { key: 'overlay6', label: 'Teint', opacity: true },
    { key: 'overlay7', label: 'Coups de soleil', opacity: true },
    { key: 'overlay9', label: 'Taches de rousseur', opacity: true },
    { key: 'overlay11', label: 'Imperfections du corps', view: 'torso', opacity: true },
    { key: 'overlay12', label: 'Autres imperfections du corps', view: 'torso', opacity: true },
  ] },
  { label: 'Cheveux', icon: Scissors, view: 'head', fields: [
    { key: 'hair', label: 'Coupe', colors: [color('hair_color', 'hair'), color('hair_highlight', 'hair', 'Mèches')] },
    { key: 'overlay2', label: 'Sourcils', opacity: true, colors: [color('overlay2_color', 'hair')] },
    { key: 'overlay1', label: 'Barbe', sex: 'm', opacity: true, colors: [color('overlay1_color', 'hair')] },
    { key: 'overlay10', label: 'Torse', sex: 'm', view: 'torso', opacity: true, colors: [color('overlay10_color', 'hair')] },
  ] },
  { label: 'Maquillage', icon: Drama, view: 'head', fields: [
    { key: 'overlay4', label: 'Maquillage', opacity: true },
    { key: 'overlay5', label: 'Fard à joues', opacity: true, colors: [color('overlay5_color', 'makeup')] },
    { key: 'overlay8', label: 'Rouge à lèvres', opacity: true, colors: [color('overlay8_color', 'makeup')] },
  ] },
  { label: 'Vêtements', icon: Shirt, view: 'body', fields: [
    { key: 'component11', label: 'Haut', view: 'torso', texture: true },
    { key: 'component8', label: 'Sous-haut', view: 'torso', texture: true },
    { key: 'component3', label: 'Bras et gants', view: 'torso', texture: true },
    { key: 'component4', label: 'Pantalon', view: 'legs', texture: true },
    { key: 'component6', label: 'Chaussures', view: 'feet', texture: true },
    { key: 'component7', label: 'Cou et cravate', view: 'torso', texture: true },
    { key: 'component5', label: 'Sac', view: 'torso', texture: true },
    { key: 'component9', label: 'Gilet', view: 'torso', texture: true },
    { key: 'component10', label: 'Badge', view: 'torso', texture: true },
    { key: 'component1', label: 'Masque', view: 'head', texture: true },
  ] },
  { label: 'Accessoires', icon: Glasses, view: 'head', fields: [
    { key: 'prop0', label: 'Chapeau', texture: true },
    { key: 'prop1', label: 'Lunettes', texture: true },
    { key: 'prop2', label: 'Oreilles', texture: true },
    { key: 'prop6', label: 'Montre', view: 'body', texture: true },
    { key: 'prop7', label: 'Bracelet', view: 'body', texture: true },
  ] },
]

// The game's own names; the position is the head's number.
const heads = [
  'Benjamin', 'Daniel', 'Joshua', 'Noah', 'Andrew', 'Juan', 'Alex', 'Isaac', 'Evan', 'Ethan', 'Vincent', 'Angel',
  'Diego', 'Adrian', 'Gabriel', 'Michael', 'Santiago', 'Kevin', 'Louis', 'Samuel', 'Anthony', 'Hannah', 'Audrey',
  'Jasmine', 'Giselle', 'Amelia', 'Isabella', 'Zoe', 'Ava', 'Camila', 'Violet', 'Sophia', 'Evelyn', 'Nicole', 'Ashley',
  'Grace', 'Brianna', 'Natalie', 'Olivia', 'Elizabeth', 'Charlotte', 'Emma', 'Claude', 'Niko', 'John', 'Misty',
].map((label, value) => ({ value, label }))
const isMother = (head: number) => (head >= 21 && head <= 41) || head === 45

export const parents = {
  mother: heads.filter(({ value }) => isMother(value)),
  father: heads.filter(({ value }) => !isMother(value)),
}
