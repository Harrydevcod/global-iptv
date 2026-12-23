import { describe, expect, it } from 'vitest';
import { sizedImage } from './imageSize';

describe('sizedImage', () => {
  it('reduz capas do TMDB', () => {
    expect(sizedImage('https://image.tmdb.org/t/p/original/abc.jpg', 140)).toBe('https://image.tmdb.org/t/p/w342/abc.jpg');
    expect(sizedImage('http://image.tmdb.org/t/p/w600_and_h900_bestv2/abc.jpg', 140)).toBe('http://image.tmdb.org/t/p/w600_and_h900_bestv2/abc.jpg');
    expect(sizedImage('https://image.tmdb.org/t/p/w500/abc.jpg', 1280)).toBe('https://image.tmdb.org/t/p/w1280/abc.jpg');
  });
  it('deixa outros endereços', () => {
    expect(sizedImage('http://srv.tv/images/x.png', 140)).toBe('http://srv.tv/images/x.png');
  });
});
