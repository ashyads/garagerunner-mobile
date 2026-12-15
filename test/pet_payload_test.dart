import 'package:garagerunner_mobile/features/clients/clients_api.dart';
import 'package:garagerunner_mobile/features/clients/pet_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const masters = PetMasters(
    items: [
      MasterType(id: 11, type: 'Dog Breed Type', name: 'Beagle'),
      MasterType(id: 21, type: 'Dog Coat Color Type', name: 'Brown'),
      MasterType(id: 31, type: 'Pet Gender Type', name: 'Male'),
      MasterType(id: 41, type: 'Boolean Type', name: 'Yes'),
      MasterType(id: 42, type: 'Boolean Type', name: 'No'),
    ],
  );

  PetFields fields({String breed = 'Beagle', String color = 'Brown'}) =>
      PetFields(
        name: 'Bruno',
        species: 'dog',
        breed: breed,
        sex: 'Male',
        dob: DateTime.utc(2022, 3, 4),
        weightKg: 12.5,
        color: color,
        neutered: true,
        microchip: 'X1',
      );

  test('new pet maps names to master ids', () {
    final b = petBody(fields(), masters);
    expect(b['type'], 'Dog');
    expect(b['breedId'], 11);
    expect(b['colorId'], 21);
    expect(b['genderId'], 31);
    expect(b['neuteredId'], 41);
    expect(b['metrics'], containsPair('weight', {'value': 12.5, 'unit': 'kg'}));
    expect(b['petParents'], isEmpty);
  });

  test('edit keeps fields the form does not show', () {
    final base = {
      'marks': 'white patch',
      'behavior': {'id': 5},
      'breed': {'id': 99, 'name': 'Mixed'},
      'metrics': [
        {'name': 'height', 'value': '40', 'unit': 'cm'},
        {'name': 'heartRate', 'value': '88.2'},
      ],
      'petParents': [
        {
          'name': 'Asha',
          'phone': '1',
          'email': '',
          'relation': {'id': 3},
        },
      ],
    };
    final b = petBody(fields(breed: 'Mixed'), masters, base: base);
    expect(b['marks'], 'white patch');
    expect(b['behaviorId'], 5);
    expect(b['breedId'], 99); // not in masters, unchanged name
    final metrics = b['metrics'] as Map;
    expect(metrics['height'], {'value': 40.0, 'unit': 'cm'});
    expect(metrics['heartRate'], 88);
    expect((b['petParents'] as List).single['relation'], 3);
  });
}
