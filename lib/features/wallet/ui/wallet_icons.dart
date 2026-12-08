import 'package:flutter/widgets.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Maps the kebab-case icon names stored in `money_categories.icon`
/// (seed set + manage-screen picker) to Lucide [IconData]. Unknown or
/// null names fall back to a tag.
IconData walletIconFor(String? name) {
  switch (name) {
    case 'utensils':
      return LucideIcons.utensils;
    case 'car':
      return LucideIcons.car;
    case 'bus':
      return LucideIcons.bus;
    case 'train':
      return LucideIcons.train;
    case 'bike':
      return LucideIcons.bike;
    case 'plane':
      return LucideIcons.plane;
    case 'receipt':
      return LucideIcons.receipt;
    case 'shopping-bag':
      return LucideIcons.shoppingBag;
    case 'shopping-cart':
      return LucideIcons.shoppingCart;
    case 'heart-pulse':
      return LucideIcons.heartPulse;
    case 'graduation-cap':
      return LucideIcons.graduationCap;
    case 'tag':
      return LucideIcons.tag;
    case 'banknote':
      return LucideIcons.banknote;
    case 'circle-plus':
      return LucideIcons.plusCircle;
    case 'coins':
      return LucideIcons.coins;
    case 'wallet':
      return LucideIcons.wallet;
    case 'piggy-bank':
      return LucideIcons.piggyBank;
    case 'pizza':
      return LucideIcons.pizza;
    case 'coffee':
      return LucideIcons.coffee;
    case 'gift':
      return LucideIcons.gift;
    case 'briefcase':
      return LucideIcons.briefcase;
    case 'home':
      return LucideIcons.home;
    case 'dumbbell':
      return LucideIcons.dumbbell;
    case 'book-open':
      return LucideIcons.bookOpen;
    case 'baby':
      return LucideIcons.baby;
    case 'smartphone':
      return LucideIcons.smartphone;
    case 'gamepad':
      return LucideIcons.gamepad;
    case 'music':
      return LucideIcons.music;
    case 'wrench':
      return LucideIcons.wrench;
    case 'scissors':
      return LucideIcons.scissors;
    case 'fuel':
      return LucideIcons.fuel;
    default:
      return LucideIcons.tag;
  }
}

/// Icon choices offered when adding a category (kebab-case names that
/// [walletIconFor] understands).
const walletCategoryIcons = [
  'utensils',
  'coffee',
  'pizza',
  'car',
  'bus',
  'train',
  'bike',
  'plane',
  'receipt',
  'shopping-bag',
  'shopping-cart',
  'heart-pulse',
  'graduation-cap',
  'book-open',
  'briefcase',
  'home',
  'dumbbell',
  'smartphone',
  'gamepad',
  'music',
  'gift',
  'wrench',
  'scissors',
  'fuel',
  'baby',
  'banknote',
  'coins',
  'wallet',
  'piggy-bank',
  'tag',
];
