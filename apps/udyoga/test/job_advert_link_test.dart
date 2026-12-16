import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/listing_check.dart';

void main() {
  test('single job adverts are told apart from searches and study pages', () {
    for (final u in [
      'https://www.jobs.nhs.uk/candidate/jobadvert/C9153-26-0986',
      'https://www.linkedin.com/jobs/view/4100000001/',
      'https://uk.indeed.com/viewjob?jk=abc123',
      'https://apps.trac.jobs/job-advert/12345',
      'https://findajob.dwp.gov.uk/details/1234567',
      'https://www.civilservicejobs.service.gov.uk/csr/index.cgi?SID=x&jcode=1912345',
      'https://vacancies.leedsteachinghospitals.jobs/Job/JobDetail?JobId=2766',
      'https://www.healthjobsuk.com/job/UK/London/Trust/Band_5-v1234567',
    ]) {
      expect(isJobAdvert(u), isTrue, reason: u);
    }
    for (final u in [
      'https://www.jobs.nhs.uk/candidate/search/results?keyword=admin',
      'https://www.linkedin.com/learning/project-management-foundations',
      'https://www.england.nhs.uk/rtt/',
      'https://tpp-careers.com/application-process/',
      'https://learninghub.nhs.uk/catalogue/data-security-awareness',
      '',
    ]) {
      expect(isJobAdvert(u), isFalse, reason: u);
    }
  });
}
