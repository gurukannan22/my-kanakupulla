import 'package:flutter/material.dart';

import '../../application/app_controller.dart';
import '../../domain/record_tags.dart';
import '../theme.dart';

/// The book on screen. Category icons are drawn in many small widgets that
/// know only a name, so they find the owner's look here.
AppController? _book;

/// Called by [BookScope] whenever it shows a book.
void showTagsOf(AppController book) => _book = book;

/// The owner's categories and labels in the book on screen.
RecordTags get tagsInUse => _book?.tags ?? _noTags;
final _noTags = RecordTags();

/// A colour the owner can give a category or label.
class TagColor {
  const TagColor(this.label, this.base);
  final String label;

  /// The full colour, for a swatch or a label chip. The page tint and the icon
  /// colour are worked out from it so both stay readable in either mode.
  final Color base;

  Tone get tone {
    final hsl = HSLColor.fromColor(base);
    final muted = hsl.saturation.clamp(0.0, .62);
    return K.light
        ? Tone(
            hsl.withSaturation(muted).withLightness(.93).toColor(),
            hsl.withSaturation(muted).withLightness(.28).toColor(),
          )
        : Tone(
            hsl.withSaturation(muted * .55).withLightness(.19).toColor(),
            hsl.withSaturation(muted).withLightness(.76).toColor(),
          );
  }
}

/// Saved by key, so a key must never change.
const tagColors = <String, TagColor>{
  'red': TagColor('Red', Color(0xffe57373)),
  'orange': TagColor('Orange', Color(0xfff0a07a)),
  'amber': TagColor('Amber', Color(0xfff2c16b)),
  'lime': TagColor('Lime', Color(0xffc0cf6a)),
  'green': TagColor('Green', Color(0xff8fd1a8)),
  'teal': TagColor('Teal', Color(0xff6cc7bd)),
  'sky': TagColor('Sky', Color(0xff7cc4e8)),
  'blue': TagColor('Blue', Color(0xff9db8ee)),
  'violet': TagColor('Violet', Color(0xffc39be6)),
  'pink': TagColor('Pink', Color(0xffe88fae)),
  'brown': TagColor('Brown', Color(0xffc7a58c)),
  'grey': TagColor('Grey', Color(0xffaeb6c4)),
};

typedef TagIcon = ({IconData icon, String label});

/// Icons the owner can choose, by group. Saved by key, so a key must never
/// change.
const tagIconGroups = <String, Map<String, TagIcon>>{
  'Food': {
    'basket': (icon: Icons.shopping_basket_outlined, label: 'Basket'),
    'restaurant': (icon: Icons.restaurant_outlined, label: 'Restaurant'),
    'delivery': (icon: Icons.delivery_dining_outlined, label: 'Food delivery'),
    'cafe': (icon: Icons.local_cafe_outlined, label: 'Tea or coffee'),
    'meal': (icon: Icons.lunch_dining_outlined, label: 'Burger'),
    'rice': (icon: Icons.rice_bowl_outlined, label: 'Rice bowl'),
    'cake': (icon: Icons.cake_outlined, label: 'Cake'),
    'ice-cream': (icon: Icons.icecream_outlined, label: 'Ice cream'),
    'egg': (icon: Icons.egg_outlined, label: 'Egg'),
    'drink': (icon: Icons.local_bar_outlined, label: 'Drinks'),
  },
  'Home': {
    'home': (icon: Icons.home_outlined, label: 'House'),
    'key': (icon: Icons.key_outlined, label: 'Key'),
    'chair': (icon: Icons.chair_outlined, label: 'Furniture'),
    'power': (icon: Icons.bolt_rounded, label: 'Electricity'),
    'gas': (icon: Icons.propane_tank_outlined, label: 'Gas cylinder'),
    'water': (icon: Icons.water_drop_outlined, label: 'Water'),
    'cleaning': (icon: Icons.cleaning_services_outlined, label: 'Cleaning'),
    'laundry': (icon: Icons.local_laundry_service_outlined, label: 'Laundry'),
    'tools': (icon: Icons.handyman_outlined, label: 'Tools'),
    'plant': (icon: Icons.local_florist_outlined, label: 'Plant'),
  },
  'Travel': {
    'bus': (icon: Icons.directions_bus_outlined, label: 'Bus'),
    'train': (icon: Icons.train_outlined, label: 'Train'),
    'taxi': (icon: Icons.local_taxi_outlined, label: 'Taxi'),
    'car': (icon: Icons.directions_car_outlined, label: 'Car'),
    'bike': (icon: Icons.two_wheeler_outlined, label: 'Bike'),
    'cycle': (icon: Icons.pedal_bike_outlined, label: 'Cycle'),
    'fuel': (icon: Icons.local_gas_station_outlined, label: 'Fuel'),
    'flight': (icon: Icons.flight_takeoff_rounded, label: 'Flight'),
    'hotel': (icon: Icons.hotel_outlined, label: 'Hotel'),
    'beach': (icon: Icons.beach_access_outlined, label: 'Beach'),
  },
  'People': {
    'heart': (icon: Icons.favorite_outline_rounded, label: 'Heart'),
    'family': (icon: Icons.family_restroom_outlined, label: 'Family'),
    'friends': (icon: Icons.groups_outlined, label: 'Friends'),
    'child': (icon: Icons.child_care_outlined, label: 'Child'),
    'elder': (icon: Icons.elderly_outlined, label: 'Elder'),
    'gift': (icon: Icons.card_giftcard_outlined, label: 'Gift'),
    'party': (icon: Icons.celebration_outlined, label: 'Celebration'),
    'temple': (icon: Icons.temple_hindu_outlined, label: 'Temple'),
    'church': (icon: Icons.church_outlined, label: 'Church'),
    'mosque': (icon: Icons.mosque_outlined, label: 'Mosque'),
    'charity': (icon: Icons.volunteer_activism_outlined, label: 'Donation'),
    'pet': (icon: Icons.pets_outlined, label: 'Pet'),
  },
  'Shopping and care': {
    'bag': (icon: Icons.shopping_bag_outlined, label: 'Shopping bag'),
    'clothes': (icon: Icons.checkroom_outlined, label: 'Clothes'),
    'jewellery': (icon: Icons.diamond_outlined, label: 'Jewellery'),
    'devices': (icon: Icons.devices_other_outlined, label: 'Devices'),
    'hospital': (icon: Icons.local_hospital_outlined, label: 'Hospital'),
    'medicine': (icon: Icons.medication_outlined, label: 'Medicine'),
    'fitness': (icon: Icons.fitness_center_outlined, label: 'Fitness'),
    'salon': (icon: Icons.content_cut_outlined, label: 'Salon'),
    'spa': (icon: Icons.spa_outlined, label: 'Spa'),
  },
  'Fun': {
    'movie': (icon: Icons.movie_outlined, label: 'Movie'),
    'music': (icon: Icons.music_note_outlined, label: 'Music'),
    'game': (icon: Icons.sports_esports_outlined, label: 'Games'),
    'cricket': (icon: Icons.sports_cricket_outlined, label: 'Cricket'),
    'camera': (icon: Icons.photo_camera_outlined, label: 'Camera'),
    'book': (icon: Icons.menu_book_outlined, label: 'Book'),
    'art': (icon: Icons.palette_outlined, label: 'Art'),
    'star': (icon: Icons.star_outline_rounded, label: 'Star'),
  },
  'Work and money': {
    'work': (icon: Icons.work_outline_rounded, label: 'Work'),
    'laptop': (icon: Icons.laptop_mac_rounded, label: 'Laptop'),
    'school': (icon: Icons.school_outlined, label: 'Education'),
    'shop': (icon: Icons.storefront_outlined, label: 'Shop'),
    'farm': (icon: Icons.agriculture_outlined, label: 'Farm'),
    'phone': (icon: Icons.smartphone_outlined, label: 'Phone'),
    'subscription': (icon: Icons.subscriptions_outlined, label: 'Subscription'),
    'shield': (icon: Icons.health_and_safety_outlined, label: 'Insurance'),
    'document': (icon: Icons.description_outlined, label: 'Document'),
    'bank': (icon: Icons.account_balance_outlined, label: 'Bank'),
    'receipt': (icon: Icons.receipt_long_outlined, label: 'Receipt'),
    'savings': (icon: Icons.savings_outlined, label: 'Savings'),
    'cash': (icon: Icons.payments_outlined, label: 'Cash'),
    'percent': (icon: Icons.percent_rounded, label: 'Percent'),
    'flag': (icon: Icons.flag_outlined, label: 'Flag'),
    'label': (icon: Icons.label_outline_rounded, label: 'Label'),
  },
};

final Map<String, TagIcon> _icons = {
  for (final group in tagIconGroups.values) ...group,
};

/// The icon saved as [key]; null when none was chosen or a newer app saved it.
IconData? tagIcon(String key) => _icons[key]?.icon;
